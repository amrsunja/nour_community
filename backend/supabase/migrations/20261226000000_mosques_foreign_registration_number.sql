-- =============================================================================
-- Mosques outside France: generic "official registration number" instead of SIREN
-- Why: the SIREN / RNA / association 1901-1905 identifiers only exist in France.
--      A mosque registering from abroad had to invent a 9-digit SIREN to pass
--      fn_register_mosque (client request, 2026-12). docs/MOSQUES_MODULE_IMPLEMENTATION.md §3
--
-- What this changes:
--   1. fn_register_mosque picks the identifier from the country:
--        FR    -> SIREN (now checksum-verified) + RNA rules, as before;
--        other -> legal_registrations.registration_number (free format),
--                 legal_status forced to 'other', rna / siren left empty.
--      New optional parameter p_registration_number (default null), so app
--      versions already in the stores keep calling the same function.
--      Legacy fallback: an old app abroad only knows the SIREN field, so its
--      value is stored as the registration number (never in mosques.siren,
--      never in mosques_siren_uniq). The request still goes to admin review.
--   2. country_code becomes a protected column: it now decides which legal
--      identifier is required, so a mosque admin must not flip it afterwards.
--   3. fn_admin_mosque_requests also returns the registration number and a
--      same-country duplicate warning (a warning, not a unique index: free
--      formats can't be validated and a unique index would let anyone squat
--      another mosque's number).
--   4. Grants tightened to the project rule (revoke from public, anon).
--   5. fn_register_mosque closes its nour.trusted window once done, instead of
--      leaving the column guards open until the end of the transaction.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Helpers (internal: only called by the SECURITY DEFINER functions below)
-- -----------------------------------------------------------------------------

-- SIREN = 8 digits + a Luhn check digit (INSEE). Rejects ~90% of made-up numbers.
create or replace function public.fn_is_valid_siren(p_siren text)
returns boolean
language plpgsql
immutable
set search_path = public
as $$
declare
  v_sum   int := 0;
  v_digit int;
begin
  if p_siren is null or p_siren !~ '^[0-9]{9}$' then
    return false;
  end if;
  for i in 1..9 loop
    v_digit := substr(p_siren, i, 1)::int;
    if i % 2 = 0 then
      v_digit := v_digit * 2;
      if v_digit > 9 then v_digit := v_digit - 9; end if;
    end if;
    v_sum := v_sum + v_digit;
  end loop;
  return v_sum % 10 = 0;
end $$;

revoke all on function public.fn_is_valid_siren(text) from public, anon, authenticated;

-- Comparison key for free-format registration numbers: "RC/DKR 2019-B.123" -> "RCDKR2019B123".
create or replace function public.fn_normalize_registration_number(p_value text)
returns text
language sql
immutable
set search_path = public
as $$
  select nullif(upper(regexp_replace(coalesce(p_value, ''), '[^A-Za-z0-9]', '', 'g')), '');
$$;

revoke all on function public.fn_normalize_registration_number(text) from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- 2. fn_register_mosque: identifier depends on the country
--
-- The old 6-argument version is dropped, not overloaded: with both present,
-- PostgREST can't choose between them for a 6-argument call and old apps
-- would fail. Old apps' named 6-argument call resolves to this function
-- because p_registration_number has a default.
-- -----------------------------------------------------------------------------
drop function if exists public.fn_register_mosque(text, public.mosque_legal_status, text, text, text, text);

create or replace function public.fn_register_mosque(
  p_legal_name          text,
  p_legal_status        public.mosque_legal_status,
  p_rna                 text,
  p_siren               text,
  p_country_code        text,
  p_language            text default 'fr',
  p_registration_number text default null
) returns bigint
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_uid          uuid := auth.uid();
  v_mosque_id    bigint;
  v_profile      public.profiles%rowtype;
  v_is_anon      boolean;
  v_email        text;
  v_country      text;
  v_legal_status public.mosque_legal_status;
  v_rna          text;
  v_siren        text;
  v_reg_number   text;
  v_regs         jsonb := '{}'::jsonb;
begin
  if v_uid is null then raise exception 'unauthorized'; end if;

  select * into v_profile from public.profiles where id = v_uid;
  if not found then raise exception 'profile_not_found'; end if;

  -- Idempotent replay: already a mosque account -> return its mosque.
  if v_profile.account_type = 'mosque' then
    select mosque_id into v_mosque_id
      from public.mosque_admins where user_id = v_uid order by created_at limit 1;
    return v_mosque_id;
  end if;

  -- Never convert an existing worshipper silently.
  if v_profile.onboarding_completed then
    raise exception 'profile_is_worshipper';
  end if;

  select coalesce(is_anonymous, false), lower(btrim(email::text))
    into v_is_anon, v_email
    from auth.users where id = v_uid;
  if v_is_anon then raise exception 'anonymous_not_allowed'; end if;
  if nullif(v_email, '') is null then raise exception 'account_email_required'; end if;

  if p_legal_name is null or length(btrim(p_legal_name)) < 2 then raise exception 'invalid_legal_name'; end if;

  v_country := upper(coalesce(nullif(btrim(p_country_code), ''), 'FR'));
  if v_country !~ '^[A-Z]{2}$' then raise exception 'invalid_country'; end if;

  if v_country = 'FR' then
    -- French associations: SIREN mandatory, RNA mandatory for 1901 / 1905.
    v_siren := btrim(coalesce(p_siren, ''));
    if not public.fn_is_valid_siren(v_siren) then raise exception 'invalid_siren'; end if;

    v_rna := nullif(upper(btrim(coalesce(p_rna, ''))), '');
    if p_legal_status <> 'other' and v_rna is null then raise exception 'invalid_rna'; end if;
    if v_rna is not null and v_rna !~ '^W[0-9]{9}$' then raise exception 'invalid_rna'; end if;

    v_legal_status := p_legal_status;
    v_regs := jsonb_build_object('siren', v_siren)
              || case when v_rna is not null then jsonb_build_object('rna', v_rna) else '{}'::jsonb end;
  else
    -- Abroad: one official registration number, free format. The French
    -- identifiers and statuses are meaningless here and are never stored.
    -- Old apps send no p_registration_number but always a 9-digit p_siren:
    -- that value is what the manager typed as their number.
    v_reg_number := regexp_replace(
                      btrim(coalesce(nullif(btrim(p_registration_number), ''), p_siren, '')),
                      '\s+', ' ', 'g');
    if length(v_reg_number) > 50
       or v_reg_number !~ '^[A-Za-z0-9][A-Za-z0-9 ./-]*$'
       or length(coalesce(public.fn_normalize_registration_number(v_reg_number), '')) < 3 then
      raise exception 'invalid_registration_number';
    end if;

    v_legal_status := 'other';
    v_rna   := null;
    v_siren := null;
    v_regs  := jsonb_build_object('registration_number', v_reg_number);
  end if;

  insert into public.mosques (
    name, legal_name, legal_status, rna, siren, legal_registrations,
    country_code, default_language, status, created_by, email)
  values (
    btrim(p_legal_name), btrim(p_legal_name), v_legal_status, v_rna, v_siren, v_regs,
    v_country, coalesce(p_language, 'fr'), 'pending_review', v_uid, v_email)
  returning id into v_mosque_id;

  update public.mosques set slug = public.fn_mosque_slug(name, id) where id = v_mosque_id and slug is null;

  insert into public.mosque_admins (mosque_id, user_id, role) values (v_mosque_id, v_uid, 'owner');

  perform set_config('nour.trusted', 'on', true);   -- transaction-local; allows the account_type change
  update public.profiles
     set account_type = 'mosque',
         onboarding_completed = true,
         country_code = v_country
   where id = v_uid;
  perform set_config('nour.trusted', 'off', true);  -- close the window right away (same as fn_mosque_set_tax_receipts)

  return v_mosque_id;
end $$;

revoke all on function public.fn_register_mosque(text, public.mosque_legal_status, text, text, text, text, text) from public, anon;
grant execute on function public.fn_register_mosque(text, public.mosque_legal_status, text, text, text, text, text) to authenticated;

-- -----------------------------------------------------------------------------
-- 3. Column guard: country_code joins the protected legal columns
-- (same body as 20260918000000_tax_receipts_multi_country.sql + country_code)
-- -----------------------------------------------------------------------------
create or replace function public.fn_mosques_guard_columns()
returns trigger language plpgsql as $$
begin
  if not coalesce(public.is_trusted_context(), false) and not coalesce(public.is_admin(), false) then
    if new.status is distinct from old.status
       or new.review_note is distinct from old.review_note
       or new.reviewed_by is distinct from old.reviewed_by
       or new.reviewed_at is distinct from old.reviewed_at
       or new.siren is distinct from old.siren
       or new.rna is distinct from old.rna
       or new.legal_registrations is distinct from old.legal_registrations
       or new.legal_status is distinct from old.legal_status
       or new.country_code is distinct from old.country_code
       or new.donations_enabled is distinct from old.donations_enabled
       or new.can_issue_tax_receipts is distinct from old.can_issue_tax_receipts
       or new.followers_count is distinct from old.followers_count
       or new.members_count is distinct from old.members_count
       or new.views_count is distinct from old.views_count then
      raise exception 'column protected';
    end if;
  end if;

  if new.status is distinct from old.status and new.reviewed_at is not distinct from old.reviewed_at then
    new.reviewed_at := now();
    if new.reviewed_by is not distinct from old.reviewed_by then
      new.reviewed_by := auth.uid();
    end if;
  end if;

  if new.slug is null then
    new.slug := public.fn_mosque_slug(new.name, new.id);
  end if;
  return new;
end $$;

-- -----------------------------------------------------------------------------
-- 4. Nour admin requests list: registration number + duplicate warning
--
-- The returned columns change, so the function is dropped and recreated.
-- Existing columns keep their names and order (old admin builds ignore the
-- two new trailing ones).
-- -----------------------------------------------------------------------------
drop function if exists public.fn_admin_mosque_requests(public.mosque_status);

create or replace function public.fn_admin_mosque_requests(p_status public.mosque_status default null)
returns table (
  id bigint, name text, legal_name text, legal_status public.mosque_legal_status, rna text, siren text,
  country_code text, status public.mosque_status, review_note text, created_at timestamptz,
  owner_id uuid, owner_email text, owner_name text, duplicate_siren boolean,
  registration_number text, duplicate_registration boolean
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'unauthorized'; end if;
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return query
  select m.id, m.name, m.legal_name, m.legal_status, m.rna, m.siren, m.country_code, m.status, m.review_note, m.created_at,
         a.user_id, u.email::text, p.name,
         exists (select 1 from public.mosques x
                  where x.siren = m.siren and x.id <> m.id and x.status <> 'rejected'),
         nullif(m.legal_registrations ->> 'registration_number', ''),
         public.fn_normalize_registration_number(m.legal_registrations ->> 'registration_number') is not null
         and exists (select 1 from public.mosques x
                      where x.id <> m.id
                        and x.status <> 'rejected'
                        and x.country_code = m.country_code
                        and public.fn_normalize_registration_number(x.legal_registrations ->> 'registration_number')
                            = public.fn_normalize_registration_number(m.legal_registrations ->> 'registration_number'))
    from public.mosques m
    left join public.mosque_admins a on a.mosque_id = m.id and a.role = 'owner'
    left join auth.users u on u.id = a.user_id
    left join public.profiles p on p.id = a.user_id
   where p_status is null or m.status = p_status
   order by m.created_at desc;
end $$;

revoke all on function public.fn_admin_mosque_requests(public.mosque_status) from public, anon;
grant execute on function public.fn_admin_mosque_requests(public.mosque_status) to authenticated;
