-- =============================================================================
-- Streak: full number of days (docs/HOME_PREMIUM_WIDGETS_IMPLEMENTATION.md §3.1)
-- Migration under test: 20261227000000_streak_days.sql
--
-- Run: supabase test db
-- =============================================================================
begin;
create extension if not exists pgtap with schema extensions;
select plan(26);

create schema if not exists nour_test;
grant usage on schema nour_test to public;

create or replace function nour_test.new_user(p_id uuid, p_name text, p_tz int default 0)
returns uuid language plpgsql as $$
begin
  insert into auth.users (id, email, raw_user_meta_data)
  values (p_id, p_id::text || '@test.nour.local', jsonb_build_object('name', p_name));
  update public.profiles set tz_offset_minutes = p_tz where id = p_id;
  return p_id;
end $$;

create or replace function nour_test.login(p_user uuid, p_anonymous boolean default false)
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated', 'is_anonymous', p_anonymous)::text, true);
  perform set_config('role', 'authenticated', true);
end $$;

-- Completes a day the way the triggers do (both marks).
create or replace function nour_test.complete(p_user uuid, p_day date)
returns void language plpgsql as $$
begin
  perform public.fn_mark_daily_activity(p_user, 'dhikr', p_day);
  perform public.fn_mark_daily_activity(p_user, 'quick_action', p_day);
end $$;

-- 'current/days/last' of one profile.
create or replace function nour_test.streak(p_user uuid)
returns text language sql as $$
  select current_streak || '/' || streak_days || '/' || coalesce(last_streak_date::text, '-')
    from public.profiles where id = p_user;
$$;

select nour_test.new_user('b0000000-0000-4000-8000-000000000001', 'Streak A');
select nour_test.new_user('b0000000-0000-4000-8000-000000000002', 'Streak B');
select nour_test.new_user('b0000000-0000-4000-8000-000000000003', 'Streak C');
select nour_test.new_user('b0000000-0000-4000-8000-000000000004', 'Backfill');

-- ---------------------------------------------------------------------------
-- Usual path
-- ---------------------------------------------------------------------------
select is(nour_test.streak('b0000000-0000-4000-8000-000000000001'), '0/0/-', 'a new profile starts at 0');
select public.fn_mark_daily_activity('b0000000-0000-4000-8000-000000000001', 'dhikr', '2026-03-01');
select is(nour_test.streak('b0000000-0000-4000-8000-000000000001'), '0/0/-', 'half a day does not count');
select nour_test.complete('b0000000-0000-4000-8000-000000000001', '2026-03-01');
select is(nour_test.streak('b0000000-0000-4000-8000-000000000001'), '1/1/2026-03-01', 'first completed day');
select nour_test.complete('b0000000-0000-4000-8000-000000000001', '2026-03-01');
select is(nour_test.streak('b0000000-0000-4000-8000-000000000001'), '1/1/2026-03-01', 'the same day counts once');
select nour_test.complete('b0000000-0000-4000-8000-000000000001', d::date)
  from generate_series('2026-03-02'::date, '2026-03-07'::date, '1 day') d;
select is(nour_test.streak('b0000000-0000-4000-8000-000000000001'), '7/7/2026-03-07', 'seven days');
select nour_test.complete('b0000000-0000-4000-8000-000000000001', d::date)
  from generate_series('2026-03-08'::date, '2026-03-22'::date, '1 day') d;
select is(nour_test.streak('b0000000-0000-4000-8000-000000000001'), '7/22/2026-03-22',
  'after 7 days current_streak stays capped, streak_days keeps growing');

-- ---------------------------------------------------------------------------
-- Late completion
-- ---------------------------------------------------------------------------
-- 24 completed while 23 is missing: broken.
select nour_test.complete('b0000000-0000-4000-8000-000000000001', '2026-03-24');
select is(nour_test.streak('b0000000-0000-4000-8000-000000000001'), '1/1/2026-03-24', 'a missed day restarts at 1');
-- 23 completed after 24: joins both sides.
select nour_test.complete('b0000000-0000-4000-8000-000000000001', '2026-03-23');
select is(nour_test.streak('b0000000-0000-4000-8000-000000000001'), '7/24/2026-03-24',
  'yesterday completed after today joins the two runs and the date does not go back');
select nour_test.complete('b0000000-0000-4000-8000-000000000001', '2026-03-25');
select is(nour_test.streak('b0000000-0000-4000-8000-000000000001'), '7/25/2026-03-25', 'the next day continues it');

-- Short runs: 1st, 3rd, then 2nd.
select nour_test.complete('b0000000-0000-4000-8000-000000000002', '2026-02-27');
select nour_test.complete('b0000000-0000-4000-8000-000000000002', '2026-03-01');
select is(nour_test.streak('b0000000-0000-4000-8000-000000000002'), '1/1/2026-03-01', 'gap over a month end');
select nour_test.complete('b0000000-0000-4000-8000-000000000002', '2026-02-28');
select is(nour_test.streak('b0000000-0000-4000-8000-000000000002'), '3/3/2026-03-01', 'gap closed over a month end');
-- A late day that touches nothing changes nothing.
select nour_test.complete('b0000000-0000-4000-8000-000000000002', '2026-02-20');
select is(nour_test.streak('b0000000-0000-4000-8000-000000000002'), '3/3/2026-03-01', 'an isolated old day changes nothing');
select nour_test.complete('b0000000-0000-4000-8000-000000000002', '2026-03-10');
select is(nour_test.streak('b0000000-0000-4000-8000-000000000002'), '1/1/2026-03-10', 'long break restarts at 1');

-- Another user's days are never counted.
select nour_test.complete('b0000000-0000-4000-8000-000000000003', '2026-03-11');
select is(nour_test.streak('b0000000-0000-4000-8000-000000000003'), '1/1/2026-03-11', 'days are per user');

-- ---------------------------------------------------------------------------
-- The trusted flag does not leak out of the function
-- ---------------------------------------------------------------------------
select is(coalesce(current_setting('nour.trusted', true), ''), '', 'nour.trusted is restored');

-- ---------------------------------------------------------------------------
-- Backfill (same statement as the migration)
-- ---------------------------------------------------------------------------
insert into public.daily_activity (user_id, activity_date, dhikr_done, quick_action_done, streak_counted)
select 'b0000000-0000-4000-8000-000000000004', d::date, true, true, true
  from generate_series('2026-01-01'::date, '2026-04-14'::date, '1 day') d;
insert into public.daily_activity (user_id, activity_date, dhikr_done, quick_action_done, streak_counted)
values ('b0000000-0000-4000-8000-000000000004', '2025-12-30', true, true, true),
       ('b0000000-0000-4000-8000-000000000004', '2025-12-31', true, false, false);
select is(public.fn_streak_run_length('b0000000-0000-4000-8000-000000000004', '2026-04-14'), 104,
  'run length stops at the first missing or incomplete day');
select is(public.fn_streak_run_length('b0000000-0000-4000-8000-000000000004', '2026-04-15'), 0,
  'run length is 0 on a day that is not completed');

-- ---------------------------------------------------------------------------
-- Clients
-- ---------------------------------------------------------------------------
select ok(not has_function_privilege('authenticated', 'public.fn_streak_run_length(uuid, date)', 'execute'),
  'authenticated cannot call fn_streak_run_length');
select ok(not has_function_privilege('anon', 'public.fn_streak_run_length(uuid, date)', 'execute'),
  'anon cannot call fn_streak_run_length');
select ok(not has_function_privilege('authenticated', 'public.fn_mark_daily_activity(uuid, text, date)', 'execute'),
  'authenticated still cannot call fn_mark_daily_activity');
select ok(has_function_privilege('service_role', 'public.fn_mark_daily_activity(uuid, text, date)', 'execute'),
  'service_role still can');

select nour_test.login('b0000000-0000-4000-8000-000000000001');
select throws_ok(
  $$update public.profiles set streak_days = 999 where id = 'b0000000-0000-4000-8000-000000000001'$$,
  '42501', 'forbidden_column', 'a user cannot write their streak_days');
select is((select streak_days from public.profiles where id = 'b0000000-0000-4000-8000-000000000001'), 25,
  'streak_days unchanged');
select lives_ok(
  $$update public.profiles set name = 'Renamed' where id = 'b0000000-0000-4000-8000-000000000001'$$,
  'the other profile columns are still editable');
select lives_ok($$select public.fn_award_daily_ayah_ajr(5)$$, 'a real activity still works for a user');
select is(coalesce(current_setting('nour.trusted', true), ''), '', 'nour.trusted is closed for the user');

select * from finish();
rollback;
