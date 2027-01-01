-- =============================================================================
-- Legal acceptances: proof that a user accepted the Terms of Use, read the
-- Privacy Policy and (worshippers) gave explicit art. 9 GDPR consent for
-- religious-practice data, before their account type was created.
-- Why: docs/legal/01_RGPD_GAP_ANALYSIS.md §3 (P0: terms acceptance + art. 9
-- consent at sign-up). Mosque managers also accept the Mosque Partner Terms
-- and the DPA (art. 28).
--
-- The phone never decides what was accepted: the version comes from
-- app_config.legal_terms_version and the document list from the context, both
-- server-side. Append-only log, no client writes. Rows follow the account
-- (on delete cascade), as the privacy policy promises erasure on deletion.
-- =============================================================================

insert into public.app_config (key, value) values
  ('legal_terms_version', '"2.0"'::jsonb)
on conflict (key) do nothing;

create table if not exists public.legal_acceptances (
  id                     bigserial primary key,
  user_id                uuid not null references public.profiles(id) on delete cascade,
  context                text not null check (context in ('worshipper', 'mosque')),
  version                text not null,
  documents              text[] not null,
  religious_data_consent boolean not null default false,
  locale                 text,
  created_at             timestamptz not null default now()
);
create index if not exists legal_acceptances_user_idx
  on public.legal_acceptances(user_id, created_at desc);

alter table public.legal_acceptances enable row level security;

drop policy if exists legal_acceptances_self_read on public.legal_acceptances;
create policy legal_acceptances_self_read on public.legal_acceptances
  for select to authenticated using (user_id = auth.uid());

drop policy if exists legal_acceptances_admin_read on public.legal_acceptances;
create policy legal_acceptances_admin_read on public.legal_acceptances
  for select to authenticated using (public.is_admin());

-- No insert/update/delete policy: writes only via fn_accept_legal_terms.

-- -----------------------------------------------------------------------------
-- fn_accept_legal_terms
--   p_context: 'worshipper' | 'mosque' (the account type being created)
--   p_locale : language the texts were shown in (informational, ≤ 10 chars)
-- Returns the accepted version.
-- -----------------------------------------------------------------------------
create or replace function public.fn_accept_legal_terms(p_context text, p_locale text default null)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user    uuid := auth.uid();
  v_version text;
  v_docs    text[];
  v_locale  text := nullif(left(trim(coalesce(p_locale, '')), 10), '');
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;

  if p_context is null or p_context not in ('worshipper', 'mosque') then
    raise exception 'invalid_context';
  end if;

  if not exists (select 1 from public.profiles p where p.id = v_user) then
    raise exception 'profile_not_found';
  end if;

  select c.value #>> '{}' into v_version
  from public.app_config c where c.key = 'legal_terms_version';
  if v_version is null or v_version = '' then
    raise exception 'legal_version_missing';
  end if;

  v_docs := case p_context
    when 'mosque' then array['terms_of_use', 'privacy_policy', 'mosque_terms', 'mosque_dpa']
    else array['terms_of_use', 'privacy_policy']
  end;

  -- Idempotent for double taps / retries: one row per user, context and
  -- version per minute is enough proof.
  if exists (
    select 1 from public.legal_acceptances a
    where a.user_id = v_user
      and a.context = p_context
      and a.version = v_version
      and a.created_at > now() - interval '1 minute'
  ) then
    return v_version;
  end if;

  insert into public.legal_acceptances (user_id, context, version, documents, religious_data_consent, locale)
  values (v_user, p_context, v_version, v_docs, p_context = 'worshipper', v_locale);

  return v_version;
end;
$$;
revoke all on function public.fn_accept_legal_terms(text, text) from public, anon;
grant execute on function public.fn_accept_legal_terms(text, text) to authenticated;
