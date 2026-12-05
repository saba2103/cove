-- ==============================================================================
-- Cove V3.10h: one-time invite links, next to the 6-digit code. NOT APPLIED.
--
-- A link is `<web origin>/join#<token>` (or `cove://join#<token>`). The token
-- is 32 random bytes (base64url, 43 characters) made on the inviter's phone.
-- The relay stores only `token_hash` = hex SHA-256 of the token; the plain
-- token reaches the relay only as the argument of `lookup_invite_link` and
-- `redeem_invite_link`, which hash it and compare.
--
-- What a token lets the relay see: which link row is being opened (home id,
-- inviter id, its dates and state) and the signed-in user opening it, the
-- same as a 6-digit code shows today. No key, no payload, nothing decrypted.
--
-- Redeeming spends the link and makes an ordinary 10-minute row in
-- `public.pairing_codes` for the link's home and inviter. The joiner then runs
-- the existing code flow unchanged (`lookup_pairing_code`, a pending
-- `pairing_requests` row, the two words, the inviter's approval and the
-- sealed box). Every rule of 20261026000000_approved_code_invites.sql holds.
--
-- One open link per home and inviter: creating a new link cancels the old.
-- ==============================================================================

CREATE TABLE IF NOT EXISTS public.invite_links (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  token_hash TEXT NOT NULL UNIQUE CHECK (token_hash ~ '^[0-9a-f]{64}$'),
  home_id TEXT NOT NULL REFERENCES public.homes(id) ON DELETE CASCADE,
  inviter_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  expires_at TIMESTAMPTZ NOT NULL,
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'used', 'cancelled')),
  used_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  used_at TIMESTAMPTZ,
  redeemed_code TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_invite_links_home_inviter
  ON public.invite_links(home_id, inviter_id);

ALTER TABLE public.invite_links ENABLE ROW LEVEL SECURITY;

-- The inviter reads their own links (state, and the code a redeem made).
-- Every write goes through the functions below.
DROP POLICY IF EXISTS "Inviters can read their own invite links" ON public.invite_links;
CREATE POLICY "Inviters can read their own invite links"
  ON public.invite_links
  FOR SELECT
  TO authenticated
  USING (inviter_id = auth.uid());

REVOKE ALL ON TABLE public.invite_links FROM PUBLIC, anon;
GRANT SELECT ON public.invite_links TO authenticated;

-- Realtime, so the inviter's screen sees the link turn used.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
     WHERE pubname = 'supabase_realtime'
       AND schemaname = 'public'
       AND tablename = 'invite_links'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.invite_links;
  END IF;
END $$;

-- create_invite_link: a member of the home stores a new link's hash for
-- 7 days. Their other open links for the home are cancelled first.
CREATE OR REPLACE FUNCTION public.create_invite_link(
  target_home_id TEXT,
  target_token_hash TEXT
)
RETURNS SETOF public.invite_links
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.home_members hm
     WHERE hm.home_id = target_home_id AND hm.user_id = v_uid
  ) THEN
    RAISE EXCEPTION 'Not a member of this home' USING ERRCODE = '42501';
  END IF;

  UPDATE public.invite_links
     SET status = 'cancelled'
   WHERE home_id = target_home_id
     AND inviter_id = v_uid
     AND status = 'open';

  -- Tidy: links that can no longer work, older than 30 days.
  DELETE FROM public.invite_links
   WHERE inviter_id = v_uid
     AND created_at < now() - interval '30 days';

  RETURN QUERY
  INSERT INTO public.invite_links (token_hash, home_id, inviter_id, expires_at, status)
  VALUES (target_token_hash, target_home_id, v_uid, now() + interval '7 days', 'open')
  RETURNING *;
END;
$$;

REVOKE ALL ON FUNCTION public.create_invite_link(TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_invite_link(TEXT, TEXT) TO authenticated;

-- cancel_invite_link: the inviter ends their open link for the home.
CREATE OR REPLACE FUNCTION public.cancel_invite_link(target_home_id TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  UPDATE public.invite_links
     SET status = 'cancelled'
   WHERE home_id = target_home_id
     AND inviter_id = auth.uid()
     AND status = 'open';
END;
$$;

REVOKE ALL ON FUNCTION public.cancel_invite_link(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.cancel_invite_link(TEXT) TO authenticated;

-- lookup_invite_link: the joiner's preview. Returns the state for a known
-- token, and the home and inviter names only while the link is open (what
-- lookup_pairing_code returns for a code). An unknown token returns nothing
-- and counts as a failed lookup (the same 5 per hour as codes).
CREATE OR REPLACE FUNCTION public.lookup_invite_link(target_token TEXT)
RETURNS TABLE (state TEXT, home_name TEXT, inviter_name TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_link public.invite_links%ROWTYPE;
  v_state TEXT;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF (SELECT count(*) FROM public.pairing_rate_limit_events e
       WHERE e.user_id = v_uid AND e.kind = 'failed_lookup'
         AND e.created_at > now() - interval '1 hour') >= 5 THEN
    RAISE EXCEPTION 'Rate limit exceeded: at most 5 failed code lookups per hour'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_link FROM public.invite_links
   WHERE token_hash = encode(sha256(convert_to(target_token, 'UTF8')), 'hex');

  IF NOT FOUND THEN
    INSERT INTO public.pairing_rate_limit_events (user_id, kind, created_at)
    VALUES (v_uid, 'failed_lookup', now());
    RETURN;
  END IF;

  v_state := CASE
    WHEN v_link.status = 'cancelled' THEN 'cancelled'
    WHEN v_link.status = 'used' THEN 'used'
    WHEN v_link.expires_at <= now() THEN 'expired'
    ELSE 'open'
  END;

  IF v_state <> 'open' THEN
    RETURN QUERY SELECT v_state, NULL::TEXT, NULL::TEXT;
    RETURN;
  END IF;

  RETURN QUERY
  SELECT v_state,
         h.name,
         COALESCE(
           NULLIF(btrim(hm.display_name), ''),
           NULLIF(btrim(u.raw_user_meta_data->>'full_name'), ''),
           NULLIF(btrim(u.raw_user_meta_data->>'name'), ''),
           'Partner'
         )
    FROM public.homes h
    LEFT JOIN public.home_members hm
      ON hm.home_id = v_link.home_id AND hm.user_id = v_link.inviter_id
    LEFT JOIN auth.users u ON u.id = v_link.inviter_id
   WHERE h.id = v_link.home_id;
END;
$$;

REVOKE ALL ON FUNCTION public.lookup_invite_link(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.lookup_invite_link(TEXT) TO authenticated;

-- redeem_invite_link: on "Join", spends an open link and makes an ordinary
-- 10-minute pairing code for the link's home and inviter (as
-- create_pairing_code does). Returns the code. The row is locked, so two
-- opens at once cannot both redeem it.
CREATE OR REPLACE FUNCTION public.redeem_invite_link(target_token TEXT)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_link public.invite_links%ROWTYPE;
  v_code TEXT;
  v_retry INTEGER;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_link FROM public.invite_links
   WHERE token_hash = encode(sha256(convert_to(target_token, 'UTF8')), 'hex')
   FOR UPDATE;

  IF NOT FOUND OR v_link.inviter_id = v_uid THEN
    RAISE EXCEPTION 'invite link unknown' USING ERRCODE = 'P0001';
  END IF;
  IF v_link.status = 'cancelled' THEN
    RAISE EXCEPTION 'invite link cancelled' USING ERRCODE = 'P0001';
  END IF;
  IF v_link.status = 'used' THEN
    RAISE EXCEPTION 'invite link already used' USING ERRCODE = 'P0001';
  END IF;
  IF v_link.expires_at <= now() THEN
    RAISE EXCEPTION 'invite link expired' USING ERRCODE = 'P0001';
  END IF;

  FOR v_retry IN 0..5 LOOP
    v_code := lpad((floor(random() * 900000) + 100000)::int::text, 6, '0');
    BEGIN
      INSERT INTO public.pairing_codes (code, home_id, inviter_id, expires_at, status)
      VALUES (v_code, v_link.home_id, v_link.inviter_id, now() + interval '10 minutes', 'open');
      EXIT;
    EXCEPTION WHEN unique_violation THEN
      IF v_retry = 5 THEN
        RAISE;
      END IF;
    END;
  END LOOP;

  UPDATE public.invite_links
     SET status = 'used', used_by = v_uid, used_at = now(), redeemed_code = v_code
   WHERE id = v_link.id;

  RETURN v_code;
END;
$$;

REVOKE ALL ON FUNCTION public.redeem_invite_link(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.redeem_invite_link(TEXT) TO authenticated;
