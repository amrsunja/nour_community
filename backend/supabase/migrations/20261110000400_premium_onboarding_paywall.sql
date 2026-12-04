-- =============================================================================
-- Premium — end-of-onboarding paywall, shown once in a lifetime.
-- Why: docs/v2_premium/04_PAYWALL_AND_GATING.md §4.3 + 02 R2.7.
--   * profiles.onboarding_paywall_shown_at, set only by the server RPC
--     (marked BEFORE the paywall shows: never twice, even after a reinstall).
--   * Guard trigger: clients cannot set or reset the column directly.
-- =============================================================================

alter table public.profiles
  add column if not exists onboarding_paywall_shown_at timestamptz;

create or replace function public.fn_mark_onboarding_paywall_shown()
returns timestamptz
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_at   timestamptz;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  perform set_config('nour.trusted', 'on', true);
  update public.profiles
     set onboarding_paywall_shown_at = coalesce(onboarding_paywall_shown_at, now())
   where id = v_user
  returning onboarding_paywall_shown_at into v_at;
  perform set_config('nour.trusted', 'off', true);
  return v_at;
end;
$$;
revoke all on function public.fn_mark_onboarding_paywall_shown() from public, anon;
grant execute on function public.fn_mark_onboarding_paywall_shown() to authenticated;

create or replace function public.fn_profiles_protect_premium_columns()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.onboarding_paywall_shown_at is distinct from old.onboarding_paywall_shown_at
     and not (public.is_trusted_context() or public.is_admin()) then
    raise exception 'forbidden_column' using errcode = '42501';
  end if;
  return new;
end;
$$;
revoke all on function public.fn_profiles_protect_premium_columns() from public, anon, authenticated;

drop trigger if exists trg_profiles_protect_premium_columns on public.profiles;
create trigger trg_profiles_protect_premium_columns
  before update on public.profiles
  for each row execute function public.fn_profiles_protect_premium_columns();

-- New rows: the column must start empty whatever the client sends.
create or replace function public.fn_profiles_premium_columns_on_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_trusted_context() then
    new.onboarding_paywall_shown_at := null;
  end if;
  return new;
end;
$$;
revoke all on function public.fn_profiles_premium_columns_on_insert() from public, anon, authenticated;

drop trigger if exists trg_profiles_premium_columns_on_insert on public.profiles;
create trigger trg_profiles_premium_columns_on_insert
  before insert on public.profiles
  for each row execute function public.fn_profiles_premium_columns_on_insert();
