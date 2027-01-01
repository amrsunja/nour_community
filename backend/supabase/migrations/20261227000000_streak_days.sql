-- =============================================================================
-- Streak: full number of consecutive days (profiles.streak_days)
-- Why: docs/HOME_PREMIUM_WIDGETS_IMPLEMENTATION.md §3.1. current_streak is
--      capped at 7, so the streak widget could never show "22" or "104".
--
-- What this changes:
--   1. New column profiles.streak_days. current_streak keeps its cap of 7:
--      released app versions display "current_streak/7".
--   2. fn_mark_daily_activity maintains it from daily_activity, so a day
--      completed late (e.g. tasbih taps sent the next morning) joins the days
--      on both sides of the gap.
--   3. last_streak_date never moves backwards any more. Before, completing
--      yesterday after today set it to yesterday, and the next day restarted
--      the streak at 1.
--   4. Backfill from daily_activity (streak_counted = true).
--   5. Clients can't write streak_days.
-- Idempotent.
-- =============================================================================

alter table public.profiles
  add column if not exists streak_days integer not null default 0;

comment on column public.profiles.streak_days is
  'Consecutive completed days ending at last_streak_date, uncapped. Server-maintained (fn_mark_daily_activity). It does not drop by itself: a reader shows 0 when last_streak_date is older than yesterday.';

-- -----------------------------------------------------------------------------
-- 1. Length of the run of completed days that ends at p_end (0 if p_end itself
--    isn't completed). Internal: takes an arbitrary user id.
-- -----------------------------------------------------------------------------
create or replace function public.fn_streak_run_length(p_user_id uuid, p_end date)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  -- Going back from p_end, the n-th completed day of the run is p_end - (n - 1).
  select count(*)::integer
    from (
      select activity_date,
             row_number() over (order by activity_date desc) as n
        from public.daily_activity
       where user_id = p_user_id
         and streak_counted
         and activity_date <= p_end
    ) d
   where d.activity_date = p_end - (d.n::integer - 1);
$$;
revoke all on function public.fn_streak_run_length(uuid, date) from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- 2. fn_mark_daily_activity (latest version: 20260604000000). Same signature,
--    same rules for current_streak on the usual path (today or a new day).
-- -----------------------------------------------------------------------------
create or replace function public.fn_mark_daily_activity(
  p_user_id uuid,
  p_mark    text,                                            -- 'dhikr' | 'quick_action'
  p_day     date default (now() at time zone 'utc')::date
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row     public.daily_activity%rowtype;
  v_profile public.profiles%rowtype;
  v_last    date;
  v_run     integer;
  v_streak  integer;
  v_trusted text;
begin
  insert into public.daily_activity (user_id, activity_date)
  values (p_user_id, p_day)
  on conflict (user_id, activity_date) do nothing;

  if p_mark = 'dhikr' then
    update public.daily_activity set dhikr_done = true
     where user_id = p_user_id and activity_date = p_day;
  elsif p_mark = 'quick_action' then
    update public.daily_activity set quick_action_done = true
     where user_id = p_user_id and activity_date = p_day;
  end if;

  select * into v_row from public.daily_activity
   where user_id = p_user_id and activity_date = p_day;

  if v_row.dhikr_done and v_row.quick_action_done and not v_row.streak_counted then
    -- Serialises two days completed at the same time: the second one counts
    -- the run with the first one already in it.
    select * into v_profile from public.profiles where id = p_user_id for update;

    update public.daily_activity set streak_counted = true
     where user_id = p_user_id and activity_date = p_day;

    v_last := greatest(coalesce(v_profile.last_streak_date, p_day), p_day);
    v_run  := public.fn_streak_run_length(p_user_id, v_last);

    if v_profile.last_streak_date is null or v_profile.last_streak_date < p_day - 1 then
      v_streak := 1;                                         -- broken: restart
    elsif v_profile.last_streak_date = p_day - 1 then
      v_streak := least(7, v_profile.current_streak + 1);
    else
      -- Same day (defensive) or a day completed late: never shorter than now.
      v_streak := greatest(v_profile.current_streak, least(7, v_run));
    end if;

    -- Opens the streak_days guard for this statement only.
    v_trusted := coalesce(current_setting('nour.trusted', true), '');
    perform set_config('nour.trusted', 'on', true);
    update public.profiles
       set current_streak   = v_streak,
           streak_days      = v_run,
           last_streak_date = v_last
     where id = p_user_id;
    perform set_config('nour.trusted', v_trusted, true);
  end if;
end;
$$;
revoke all on function public.fn_mark_daily_activity(uuid, text, date) from public, anon, authenticated;
grant execute on function public.fn_mark_daily_activity(uuid, text, date) to service_role;

-- -----------------------------------------------------------------------------
-- 3. Backfill, as far back as daily_activity goes. last_streak_date is moved
--    forward for the users hit by the bug of point 3 above.
-- -----------------------------------------------------------------------------
with latest as (
  select user_id, max(activity_date) as last_day
    from public.daily_activity
   where streak_counted
   group by user_id
), runs as (
  select user_id, last_day, public.fn_streak_run_length(user_id, last_day) as days
    from latest
)
update public.profiles p
   set streak_days      = r.days,
       last_streak_date = r.last_day
  from runs r
 where p.id = r.user_id
   and (p.last_streak_date is null or p.last_streak_date <= r.last_day)
   and (p.streak_days, p.last_streak_date) is distinct from (r.days, r.last_day);

-- -----------------------------------------------------------------------------
-- 4. Column guard. profiles_self_update lets users update their own row.
-- -----------------------------------------------------------------------------
create or replace function public.fn_profiles_protect_streak_days()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if coalesce(public.is_trusted_context(), false) then
    return new;
  end if;
  if tg_op = 'INSERT' then
    new.streak_days := 0;
  elsif new.streak_days is distinct from old.streak_days
        and not coalesce(public.is_admin(), false) then
    raise exception 'forbidden_column' using errcode = '42501';
  end if;
  return new;
end;
$$;
revoke all on function public.fn_profiles_protect_streak_days() from public, anon, authenticated;

drop trigger if exists trg_profiles_protect_streak_days on public.profiles;
create trigger trg_profiles_protect_streak_days
  before insert or update on public.profiles
  for each row execute function public.fn_profiles_protect_streak_days();
