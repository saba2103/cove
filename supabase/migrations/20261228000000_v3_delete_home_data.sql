-- ==============================================================================
-- Cove V3.21aa: remove a home's rows after Delete everything. NOT APPLIED.
-- V3.21ae: a third function for the alone path (edited in place; still not
-- applied).
--
-- DO NOT APPLY AUTOMATICALLY. Checked in for Saba to read and run by hand in
-- the SQL editor (see product/DELETE_EVERYTHING_V3.md, "The server cleanup
-- (V3.21aa)"). Until it is run, Delete everything still wipes the phones and
-- the server keeps the home's rows.
--
-- What it removes, for one home id: the `homes` row, and through the
-- ON DELETE CASCADE foreign keys every row that hangs off it:
--   home_members      (home_id  -> homes, cascade)
--   home_events       (home_id  -> homes, cascade)
--   event_deliveries  (event_id -> home_events, cascade)
--   pairing_codes     (home_id  -> homes, cascade)
--   pairing_requests  (code     -> pairing_codes, cascade)
--   invite_links      (home_id  -> homes, cascade)
-- Every table that references a home cascades, so no other DELETE is needed.
--
-- What it never touches:
--   storage.objects   deleting a row there does not remove the stored bytes;
--                     the app removes files through the Storage API.
--   auth.users        the Google sign-in user stays.
--   user_devices      per user, not per home; each phone removes its own.
--   pairing_rate_limit_events  per user, no home id.
--
-- Three functions:
--   public._delete_home_rows(home id)        does the removal. Owner role only
--                                            (the SQL editor), for the sweep.
--   public.delete_home_server_data(home id)  what the asker calls after the
--                                            other phone's yes. A signed-in
--                                            member of that home only; anyone
--                                            else gets the zero result and
--                                            nothing changes, with no error.
--   public.delete_home_server_data_alone(home id)
--                                            what the alone path calls. The
--                                            server decides who is alone: it
--                                            locks the home row and counts its
--                                            members. Exactly one (the caller):
--                                            the removal, with "alone": true.
--                                            Two or more: nothing is touched,
--                                            the zero result with
--                                            "alone": false. Signed out, no id
--                                            or not a member: the same zero
--                                            result with "alone": false. The
--                                            count and the delete are one
--                                            transaction, so a partner joining
--                                            at that moment cannot slip between.
-- They return {"home": true|false, "members": n, "events": n, "deliveries": n};
-- the third adds "alone": true|false.
--
-- Idempotent: CREATE OR REPLACE, REVOKE and GRANT repeat safely. Installing it
-- changes no row of any table.
--
-- Note: schema.sql and patch_sync_fix.sql end with
-- `GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated, anon`.
-- If either is run again after this file, run this file again too.
-- ==============================================================================

CREATE OR REPLACE FUNCTION public._delete_home_rows(p_home_id TEXT)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_home BOOLEAN;
  v_members INT;
  v_events INT;
  v_deliveries INT;
BEGIN
  -- Lock the home row so the counts match what the delete removes.
  PERFORM 1 FROM public.homes WHERE id = p_home_id FOR UPDATE;
  v_home := FOUND;

  IF NOT v_home THEN
    RETURN jsonb_build_object('home', false, 'members', 0, 'events', 0, 'deliveries', 0);
  END IF;

  SELECT count(*) INTO v_members FROM public.home_members WHERE home_id = p_home_id;
  SELECT count(*) INTO v_events FROM public.home_events WHERE home_id = p_home_id;
  SELECT count(*) INTO v_deliveries
    FROM public.event_deliveries d
    JOIN public.home_events e ON e.id = d.event_id
   WHERE e.home_id = p_home_id;

  -- The cascades remove members, events, deliveries, codes, requests and links.
  DELETE FROM public.homes WHERE id = p_home_id;

  RETURN jsonb_build_object(
    'home', true,
    'members', v_members,
    'events', v_events,
    'deliveries', v_deliveries
  );
END;
$$;

REVOKE ALL ON FUNCTION public._delete_home_rows(TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public._delete_home_rows(TEXT) FROM anon;
REVOKE ALL ON FUNCTION public._delete_home_rows(TEXT) FROM authenticated;
REVOKE ALL ON FUNCTION public._delete_home_rows(TEXT) FROM service_role;

CREATE OR REPLACE FUNCTION public.delete_home_server_data(p_home_id TEXT)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  -- Signed out, or not a member: the same zero result as a missing home.
  IF auth.uid() IS NULL OR p_home_id IS NULL OR NOT public.is_home_member(p_home_id) THEN
    RETURN jsonb_build_object('home', false, 'members', 0, 'events', 0, 'deliveries', 0);
  END IF;

  RETURN public._delete_home_rows(p_home_id);
END;
$$;

REVOKE ALL ON FUNCTION public.delete_home_server_data(TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.delete_home_server_data(TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.delete_home_server_data(TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.delete_home_server_data_alone(p_home_id TEXT)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_count INT;
BEGIN
  -- Signed out, or not a member: the zero result, nothing touched.
  IF auth.uid() IS NULL OR p_home_id IS NULL OR NOT public.is_home_member(p_home_id) THEN
    RETURN jsonb_build_object('home', false, 'members', 0, 'events', 0, 'deliveries', 0, 'alone', false);
  END IF;

  -- Lock the home row: a partner joining now waits until this ends.
  PERFORM 1 FROM public.homes WHERE id = p_home_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('home', false, 'members', 0, 'events', 0, 'deliveries', 0, 'alone', false);
  END IF;

  SELECT count(*) INTO v_count FROM public.home_members WHERE home_id = p_home_id;
  IF v_count <> 1 THEN
    -- Someone else is still a member: their phone says yes first.
    RETURN jsonb_build_object('home', false, 'members', 0, 'events', 0, 'deliveries', 0, 'alone', false);
  END IF;

  RETURN public._delete_home_rows(p_home_id) || jsonb_build_object('alone', true);
END;
$$;

REVOKE ALL ON FUNCTION public.delete_home_server_data_alone(TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.delete_home_server_data_alone(TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.delete_home_server_data_alone(TEXT) TO authenticated;

-- ==============================================================================
-- Rollback (run by hand only; removes the three functions, no data changes):
--
-- DROP FUNCTION IF EXISTS public.delete_home_server_data_alone(TEXT);
-- DROP FUNCTION IF EXISTS public.delete_home_server_data(TEXT);
-- DROP FUNCTION IF EXISTS public._delete_home_rows(TEXT);
-- ==============================================================================
