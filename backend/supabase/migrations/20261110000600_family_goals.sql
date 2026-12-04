-- =============================================================================
-- Family goals (P6) — templates, owner RPCs, progress engine, milestones.
-- Why: docs/v2_premium/05_FAMILY_PACK.md §9.
--
--   * Progress is automatic, from database triggers in the SAME transaction as
--     the activity (ajr_log / quiz_plays / daily_activity).
--   * The tracker swallows its own errors: a broken goal never fails an ajr
--     award (exception block = savepoint).
--   * Milestones (25/50/75/100 %) are idempotent by primary key; each one
--     enqueues exactly one push for the whole family.
-- =============================================================================

insert into public.family_goal_templates (kind, target_per_member, duration_days, sort_order) values
  ('family_dhikr',      1000, 7,    10),
  ('family_quiz',          3, 7,    20),
  ('family_daily_dua',     7, 7,    30),
  ('family_quran',         7, 7,    40),
  ('family_ramadan',      30, null, 50)
on conflict (kind) do nothing;

-- Admin-maintained Ramadan windows (client to confirm the dates every year).
insert into public.app_config (key, value) values
  ('ramadan_dates', '{"2027": ["2027-02-08", "2027-03-09"]}'::jsonb)
on conflict (key) do nothing;

-- -----------------------------------------------------------------------------
-- Helpers (internal)
-- -----------------------------------------------------------------------------
create or replace function public.fn_family_goal_is_per_day(p_kind text)
returns boolean
language sql
immutable
set search_path = public
as $$
  select p_kind in ('family_daily_dua', 'family_quran', 'family_ramadan');
$$;
revoke all on function public.fn_family_goal_is_per_day(text) from public, anon, authenticated;

-- Ramadan window [start, end] (inclusive local dates) containing p_day, if any.
create or replace function public.fn_ramadan_window(p_day date)
returns table (starts_on date, ends_on date)
language sql
stable
security definer
set search_path = public
as $$
  select (e.value ->> 0)::date, (e.value ->> 1)::date
    from public.app_config c, jsonb_each(c.value) e
   where c.key = 'ramadan_dates'
     and jsonb_typeof(e.value) = 'array'
     and p_day between (e.value ->> 0)::date and (e.value ->> 1)::date
   limit 1;
$$;
revoke all on function public.fn_ramadan_window(date) from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Progress engine
-- -----------------------------------------------------------------------------
create or replace function public.fn_family_goal_track(
  p_user   uuid,
  p_kind   text,
  p_amount int,
  p_day    date
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_group   uuid;
  v_goal    public.family_goals%rowtype;
  v_amount  int;
  v_old     int;
  v_new     int;
  v_rows    int;
  v_pct     int;
begin
  if p_user is null or coalesce(p_amount, 0) <= 0 then return; end if;

  begin
    select group_id into v_group from public.family_members where user_id = p_user;
    if v_group is null then return; end if;
    if not public.fn_family_is_active(v_group) then return; end if;

    for v_goal in
      select * from public.family_goals
       where group_id = v_group and kind = p_kind and status = 'active'
         and now() between starts_at and ends_at
       for update
    loop
      if public.fn_family_goal_is_per_day(p_kind) then
        insert into public.family_goal_contributions(goal_id, user_id, day, amount)
        values (v_goal.id, p_user, p_day, 1)
        on conflict (goal_id, user_id, day) do nothing;
        get diagnostics v_rows = row_count;
        if v_rows = 0 then continue; end if;
        v_amount := 1;
      else
        insert into public.family_goal_contributions(goal_id, user_id, day, amount)
        values (v_goal.id, p_user, p_day, p_amount)
        on conflict (goal_id, user_id, day)
        do update set amount = public.family_goal_contributions.amount + excluded.amount;
        v_amount := p_amount;
      end if;

      v_old := v_goal.progress;
      v_new := least(v_goal.target, v_old + v_amount);
      if v_new = v_old then continue; end if;

      update public.family_goals
         set progress     = v_new,
             status       = case when v_new >= target then 'completed' else status end,
             completed_at = case when v_new >= target then now() else completed_at end
       where id = v_goal.id;

      foreach v_pct in array array[25, 50, 75, 100] loop
        if v_old * 100 < v_pct * v_goal.target and v_new * 100 >= v_pct * v_goal.target then
          insert into public.family_goal_milestones(goal_id, pct) values (v_goal.id, v_pct)
          on conflict do nothing;
          get diagnostics v_rows = row_count;
          if v_rows > 0 then
            perform public.fn_push_enqueue('family_milestone',
              public.fn_family_member_ids(v_group, null), 'family_goal_milestone',
              jsonb_build_object('kind', p_kind, 'pct', v_pct, 'target', v_goal.target),
              'https://nour-community.com/family', 'goal_' || v_goal.id::text);
          end if;
        end if;
      end loop;
    end loop;
  exception when others then
    raise warning 'family_goal_track failed: %', sqlerrm;   -- NEVER break the activity
  end;
end;
$$;
revoke all on function public.fn_family_goal_track(uuid, text, int, date) from public, anon, authenticated;

-- ajr_log → dhikr reps / daily dua / daily ayah
create or replace function public.fn_family_goal_on_ajr()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_day  date;
  v_reps int;
begin
  -- Cheap exit for users outside any family.
  if not exists (select 1 from public.family_members where user_id = new.user_id) then
    return null;
  end if;
  v_day := coalesce(new.earned_on, public.fn_local_date(new.user_id));

  if new.source = 'dhikr' then
    select coalesce(d.min_count, 0) into v_reps from public.dhikrs d where d.id = new.source_id;
    perform public.fn_family_goal_track(new.user_id, 'family_dhikr', coalesce(v_reps, 0), v_day);
  elsif new.source = 'dua' and new.source_id is null then
    perform public.fn_family_goal_track(new.user_id, 'family_daily_dua', 1, v_day);
  elsif new.source = 'ayah' then
    perform public.fn_family_goal_track(new.user_id, 'family_quran', 1, v_day);
  end if;
  return null;
exception when others then
  raise warning 'fn_family_goal_on_ajr failed: %', sqlerrm;
  return null;
end;
$$;
revoke all on function public.fn_family_goal_on_ajr() from public, anon, authenticated;

drop trigger if exists trg_ajr_log_family_goals on public.ajr_log;
create trigger trg_ajr_log_family_goals
  after insert on public.ajr_log
  for each row execute function public.fn_family_goal_on_ajr();

-- quiz_plays → 1 per quiz played
create or replace function public.fn_family_goal_on_quiz()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (select 1 from public.family_members where user_id = new.user_id) then
    perform public.fn_family_goal_track(new.user_id, 'family_quiz', 1, new.play_date);
  end if;
  return null;
exception when others then
  raise warning 'fn_family_goal_on_quiz failed: %', sqlerrm;
  return null;
end;
$$;
revoke all on function public.fn_family_goal_on_quiz() from public, anon, authenticated;

drop trigger if exists trg_quiz_plays_family_goals on public.quiz_plays;
create trigger trg_quiz_plays_family_goals
  after insert on public.quiz_plays
  for each row execute function public.fn_family_goal_on_quiz();

-- daily_activity streak_counted false → true, within Ramadan
create or replace function public.fn_family_goal_on_streak()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.streak_counted and not coalesce(old.streak_counted, false)
     and exists (select 1 from public.family_members where user_id = new.user_id)
     and exists (select 1 from public.fn_ramadan_window(new.activity_date)) then
    perform public.fn_family_goal_track(new.user_id, 'family_ramadan', 1, new.activity_date);
  end if;
  return null;
exception when others then
  raise warning 'fn_family_goal_on_streak failed: %', sqlerrm;
  return null;
end;
$$;
revoke all on function public.fn_family_goal_on_streak() from public, anon, authenticated;

drop trigger if exists trg_daily_activity_family_goals on public.daily_activity;
create trigger trg_daily_activity_family_goals
  after update of streak_counted on public.daily_activity
  for each row execute function public.fn_family_goal_on_streak();

-- -----------------------------------------------------------------------------
-- Owner RPCs
-- -----------------------------------------------------------------------------
create or replace function public.fn_family_create_goal(p_kind text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user     uuid := auth.uid();
  v_group    uuid;
  v_tpl      public.family_goal_templates%rowtype;
  v_members  int;
  v_ends     timestamptz;
  v_offset   int;
  v_ramadan  record;
  v_goal     public.family_goals%rowtype;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;

  select id into v_group from public.family_groups where owner_id = v_user for update;
  if v_group is null then raise exception 'not_family_owner'; end if;
  if not public.fn_family_is_active(v_group) then raise exception 'family_inactive'; end if;

  select * into v_tpl from public.family_goal_templates where kind = p_kind and is_enabled;
  if not found then raise exception 'invalid_goal'; end if;

  update public.family_goals set status = 'expired'
   where group_id = v_group and status = 'active' and ends_at < now();

  if (select count(*) from public.family_goals where group_id = v_group and status = 'active') >= 3 then
    raise exception 'family_goal_limit';
  end if;
  if exists (select 1 from public.family_goals where group_id = v_group and status = 'active' and kind = p_kind) then
    raise exception 'family_goal_duplicate';
  end if;

  select count(*) into v_members from public.family_members where group_id = v_group;

  if v_tpl.duration_days is null then
    select * into v_ramadan from public.fn_ramadan_window(public.fn_local_date(v_user));
    if v_ramadan.ends_on is null then raise exception 'ramadan_not_active'; end if;
    v_offset := coalesce((select tz_offset_minutes from public.profiles where id = v_user), 0);
    v_ends := public.fn_local_day_start(v_ramadan.ends_on + 1, v_offset);
  else
    v_ends := now() + make_interval(days => v_tpl.duration_days);
  end if;

  insert into public.family_goals(group_id, kind, target, ends_at, created_by)
  values (v_group, p_kind, greatest(1, v_tpl.target_per_member * v_members), v_ends, v_user)
  returning * into v_goal;

  perform public.fn_push_enqueue('family_goal_started',
    array(select m.user_id from public.family_members m where m.group_id = v_group and m.user_id <> v_user),
    'family_goal_started',
    jsonb_build_object('kind', p_kind, 'target', v_goal.target),
    'https://nour-community.com/family', 'goal_' || v_goal.id::text);

  return jsonb_build_object('id', v_goal.id, 'kind', v_goal.kind, 'target', v_goal.target,
                            'progress', v_goal.progress, 'status', v_goal.status,
                            'starts_at', v_goal.starts_at, 'ends_at', v_goal.ends_at);
end;
$$;
revoke all on function public.fn_family_create_goal(text) from public, anon;
grant execute on function public.fn_family_create_goal(text) to authenticated;

create or replace function public.fn_family_cancel_goal(p_goal_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user  uuid := auth.uid();
  v_group uuid;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select id into v_group from public.family_groups where owner_id = v_user;
  if v_group is null then raise exception 'not_family_owner'; end if;

  update public.family_goals set status = 'cancelled'
   where id = p_goal_id and group_id = v_group and status = 'active';
  if not found then raise exception 'invalid_goal'; end if;
end;
$$;
revoke all on function public.fn_family_cancel_goal(uuid) from public, anon;
grant execute on function public.fn_family_cancel_goal(uuid) to authenticated;

-- Expiry job (cron */30). No push (not in the quote).
create or replace function public.fn_family_goals_expire()
returns int
language plpgsql
security definer
set search_path = public
as $$
declare v_n int;
begin
  update public.family_goals set status = 'expired'
   where status = 'active' and ends_at < now();
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;
revoke all on function public.fn_family_goals_expire() from public, anon, authenticated;
grant execute on function public.fn_family_goals_expire() to service_role;

do $$
begin
  begin
    create extension if not exists pg_cron;
  exception when others then
    raise notice 'pg_cron not available (%): schedule family-goals-expire manually.', sqlerrm;
  end;
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'family-goals-expire';
    perform cron.schedule('family-goals-expire', '*/30 * * * *', 'select public.fn_family_goals_expire()');
  end if;
end $$;
