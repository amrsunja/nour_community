-- =============================================================================
-- Premium P0 — close the ajr-inflation holes before the family leaderboard.
-- Why: docs/v2_premium/02_SECURITY_RULES.md §6 (P0.1 → P0.4). The family top 5
--      ranks members by ajr, so ajr must stop being client-controlled.
--
--   P0.1  fn_award_daily_ayah_ajr / fn_award_daily_dua_ajr ignore p_ajr (5).
--   P0.2  fn_award_dua_ajr / fn_award_hadith_ajr ignore p_ajr, use the catalog
--         value, and refuse unknown ids (no more farming with fake ids).
--   P0.3  fn_mark_daily_activity / fn_sync_daily_dhikr_totals are service-role
--         only (they take an arbitrary user id).
--   P0.4  dhikr_progress guard: server-checked day window + daily count cap.
--
-- Signatures are unchanged so old app versions keep working.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Tunable cap for P0.4 (count ≤ min_count × multiplier per dhikr per day).
-- -----------------------------------------------------------------------------
insert into public.app_config (key, value) values
  ('dhikr_daily_cap_multiplier', '100'::jsonb)
on conflict (key) do nothing;

-- -----------------------------------------------------------------------------
-- P0.1 — daily ayah / daily dua: constant server reward.
-- -----------------------------------------------------------------------------
create or replace function public.fn_award_daily_ayah_ajr(
  p_ajr integer default 5          -- ignored (kept for old app versions)
)
returns bigint
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_ajr  constant integer := 5;
  v_day  date;
  v_done boolean;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  v_day := public.fn_local_date(v_user);

  select exists (
    select 1 from public.ajr_log
     where user_id = v_user and source = 'ayah'
       and coalesce(earned_on, (created_at at time zone 'utc')::date) = v_day
  ) into v_done;

  if not v_done then
    insert into public.ajr_log (user_id, earned_ajr, source, source_id, earned_on)
    values (v_user, v_ajr, 'ayah', null, v_day);
    perform public.fn_mark_daily_activity(v_user, 'quick_action', v_day);
  end if;

  return coalesce((
    select sum(earned_ajr)::bigint from public.ajr_log
     where user_id = v_user and source = 'ayah'
  ), 0);
end;
$$;
revoke all on function public.fn_award_daily_ayah_ajr(integer) from public, anon;
grant execute on function public.fn_award_daily_ayah_ajr(integer) to authenticated;

create or replace function public.fn_award_daily_dua_ajr(
  p_ajr integer default 5          -- ignored (kept for old app versions)
)
returns bigint
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_ajr  constant integer := 5;
  v_day  date;
  v_done boolean;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  v_day := public.fn_local_date(v_user);

  select exists (
    select 1 from public.ajr_log
     where user_id = v_user and source = 'dua' and source_id is null
       and coalesce(earned_on, (created_at at time zone 'utc')::date) = v_day
  ) into v_done;

  if not v_done then
    insert into public.ajr_log (user_id, earned_ajr, source, source_id, earned_on)
    values (v_user, v_ajr, 'dua', null, v_day);
    perform public.fn_mark_daily_activity(v_user, 'quick_action', v_day);
  end if;

  return coalesce((
    select sum(earned_ajr)::bigint from public.ajr_log
     where user_id = v_user and source = 'dua'
  ), 0);
end;
$$;
revoke all on function public.fn_award_daily_dua_ajr(integer) from public, anon;
grant execute on function public.fn_award_daily_dua_ajr(integer) to authenticated;

-- -----------------------------------------------------------------------------
-- P0.2 — per-dua / per-hadith reads: catalog value only, unknown id refused.
-- -----------------------------------------------------------------------------
create or replace function public.fn_award_dua_ajr(
  p_dua_id bigint,
  p_ajr    integer default null    -- ignored (kept for old app versions)
)
returns bigint
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user  uuid := auth.uid();
  v_ajr   integer;
  v_found boolean;
  v_done  boolean;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;

  select true, coalesce(d.ajr, 5) into v_found, v_ajr
    from public.duas d where d.id = p_dua_id;
  if not coalesce(v_found, false) then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if v_ajr <= 0 then v_ajr := 5; end if;

  select exists (
    select 1 from public.ajr_log
     where user_id = v_user and source = 'dua' and source_id = p_dua_id
  ) into v_done;

  if not v_done then
    insert into public.ajr_log (user_id, earned_ajr, source, source_id)
    values (v_user, v_ajr, 'dua', p_dua_id);
    perform public.fn_mark_daily_activity(v_user, 'quick_action', public.fn_local_date(v_user));
  end if;

  return coalesce((
    select sum(earned_ajr)::bigint from public.ajr_log
     where user_id = v_user and source = 'dua'
  ), 0);
end;
$$;
revoke all on function public.fn_award_dua_ajr(bigint, integer) from public, anon;
grant execute on function public.fn_award_dua_ajr(bigint, integer) to authenticated;

create or replace function public.fn_award_hadith_ajr(
  p_hadith_id bigint,
  p_ajr       integer default null -- ignored (kept for old app versions)
)
returns bigint
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user  uuid := auth.uid();
  v_ajr   integer;
  v_found boolean;
  v_done  boolean;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;

  select true, coalesce(h.ajr, 5) into v_found, v_ajr
    from public.hadiths h where h.id = p_hadith_id;
  if not coalesce(v_found, false) then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if v_ajr <= 0 then v_ajr := 5; end if;

  select exists (
    select 1 from public.ajr_log
     where user_id = v_user and source = 'hadith' and source_id = p_hadith_id
  ) into v_done;

  if not v_done then
    insert into public.ajr_log (user_id, earned_ajr, source, source_id)
    values (v_user, v_ajr, 'hadith', p_hadith_id);
    perform public.fn_mark_daily_activity(v_user, 'quick_action', public.fn_local_date(v_user));
  end if;

  return coalesce((
    select sum(earned_ajr)::bigint from public.ajr_log
     where user_id = v_user and source = 'hadith'
  ), 0);
end;
$$;
revoke all on function public.fn_award_hadith_ajr(bigint, integer) from public, anon;
grant execute on function public.fn_award_hadith_ajr(bigint, integer) to authenticated;

-- -----------------------------------------------------------------------------
-- P0.3 — internal helpers that take an arbitrary user id: service role only.
-- SECURITY DEFINER callers (award RPCs, dhikr trigger) run as the owner and
-- keep working; submitQuiz calls it with the service role.
-- -----------------------------------------------------------------------------
revoke all on function public.fn_mark_daily_activity(uuid, text, date) from public, anon, authenticated;
grant execute on function public.fn_mark_daily_activity(uuid, text, date) to service_role;

revoke all on function public.fn_sync_daily_dhikr_totals(uuid, date) from public, anon, authenticated;
grant execute on function public.fn_sync_daily_dhikr_totals(uuid, date) to service_role;

-- -----------------------------------------------------------------------------
-- P0.4 — dhikr_progress guard (BEFORE INSERT OR UPDATE).
--   (a) progress_date must be within the user's server-computed local day ±1
--       (tolerates drift between the device and the stored tz offset);
--   (b) current_count is clamped to min_count × multiplier.
--   Decreases are allowed (the app has a reset button; the ajr trigger is
--   reset-safe because it compares against rows already logged).
-- -----------------------------------------------------------------------------
create or replace function public.fn_dhikr_progress_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_today date;
  v_min   integer;
  v_mult  integer;
  v_cap   integer;
begin
  if public.is_trusted_context() then
    return new;
  end if;

  v_today := public.fn_local_date(new.user_id);
  if new.progress_date is null
     or new.progress_date < v_today - 1
     or new.progress_date > v_today + 1 then
    raise exception 'invalid_progress_date' using errcode = '22023';
  end if;

  select d.min_count into v_min from public.dhikrs d where d.id = new.dhikr_id;
  select coalesce((value #>> '{}')::integer, 100) into v_mult
    from public.app_config where key = 'dhikr_daily_cap_multiplier';
  v_mult := greatest(1, coalesce(v_mult, 100));
  v_cap  := greatest(1, coalesce(v_min, 33)) * v_mult;

  if new.current_count > v_cap then
    new.current_count := v_cap;
  end if;
  return new;
end;
$$;
revoke all on function public.fn_dhikr_progress_guard() from public, anon, authenticated;

drop trigger if exists trg_dhikr_progress_guard on public.dhikr_progress;
create trigger trg_dhikr_progress_guard
  before insert or update on public.dhikr_progress
  for each row execute function public.fn_dhikr_progress_guard();

-- -----------------------------------------------------------------------------
-- P0.5 — no history rewrite. Review query (run manually, see PR description):
--   with t as (select user_id, sum(earned_ajr) s from public.ajr_log group by 1)
--   select * from t where s > (select percentile_cont(0.99) within group (order by s) from t)
--   order by s desc;
-- -----------------------------------------------------------------------------
