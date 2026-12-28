-- ==============================================================================
-- Cove V3.21aa: list every home, and remove an old test home's rows by hand.
--
-- Run by Saba by hand in the SQL editor, after reading the whole file. Never
-- run by the build, a test or the app. Part B needs
-- supabase/migrations/20261228000000_v3_delete_home_data.sql installed first.
--
-- Part A only reads. Part B is commented out and removes one home at a time.
-- The output of Part A shows email addresses: keep it in the SQL editor.
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- Part A: every home, newest activity first. Read only.
-- ------------------------------------------------------------------------------
SELECT
  h.id                                            AS home_id,
  h.name                                          AS home_name,
  h.created_at                                    AS created,
  creator.email                                   AS created_by,
  (SELECT count(*) FROM public.home_members m
    WHERE m.home_id = h.id)                       AS members,
  (SELECT string_agg(u.email, ', ' ORDER BY m.joined_at)
     FROM public.home_members m
     JOIN auth.users u ON u.id = m.user_id
    WHERE m.home_id = h.id)                       AS member_emails,
  (SELECT count(*) FROM public.home_events e
    WHERE e.home_id = h.id)                       AS events,
  (SELECT max(e.created_at) FROM public.home_events e
    WHERE e.home_id = h.id)                       AS newest_event
FROM public.homes h
LEFT JOIN auth.users creator ON creator.id = h.created_by
ORDER BY newest_event DESC NULLS LAST, h.created_at DESC;

-- ------------------------------------------------------------------------------
-- Part B: remove ONE finished test home's rows.
--
-- !!! READ BEFORE YOU UNCOMMENT !!!
-- - Only for a home you KNOW is a finished test home.
-- - NEVER the home in use now (the one at the top of Part A, with today's
--   events). Removing it cuts both phones off from each other.
-- - One id at a time: paste the id from Part A in place of <home id>, run
--   only that line, then comment it out again.
-- - Then run Part A again and check the home is gone and every other home is
--   still there.
-- It removes the home, its members, events, deliveries, pairing codes,
-- pairing requests and invite links. It does not remove files in Storage
-- (cove-files, avatars) or any sign-in user. It cannot be undone.
-- ------------------------------------------------------------------------------
-- SELECT public._delete_home_rows('<home id>');
