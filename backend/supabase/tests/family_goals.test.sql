-- =============================================================================
-- Family goals (05_FAMILY_PACK.md §9; 07 §2.1)
-- Migration under test: 20261110000600_family_goals.sql
--
--   * activity increments progress (quiz_plays, ajr_log dhikr/dua/ayah,
--     daily_activity.streak_counted during Ramadan)
--   * per-day kinds count once per user per day
--   * milestones 25/50/75/100 are inserted once, each with one outbox row
--     addressed to every member
--   * a broken goal never fails the ajr insert
--   * owner-only creation, limits (3 active, no duplicate kind), Ramadan window
--
-- Run: supabase test db
-- =============================================================================
begin;
create extension if not exists pgtap with schema extensions;
select plan(66);

-- ---------------------------------------------------------------------------
-- Helpers (rolled back with the transaction)
-- ---------------------------------------------------------------------------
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

create or replace function nour_test.give_family(p_user uuid, p_exp timestamptz)
returns void language sql as $$
  select public.fn_rc_apply_snapshot(p_user, jsonb_build_object(
    'premium_expires_at', p_exp, 'family_owner_expires_at', p_exp,
    'product_id', 'nour_family_annual', 'store', 'app_store', 'environment', 'SANDBOX',
    'period_type', 'normal', 'will_renew', true), 'evt_' || gen_random_uuid(), 'TEST');
$$;

create or replace function nour_test.join_family(p_owner uuid, p_member uuid)
returns void language plpgsql as $$
declare v_code text; v_res jsonb;
begin
  perform nour_test.login(p_owner);
  v_code := public.fn_family_create_invite(true) ->> 'code';
  perform nour_test.login(p_member);
  v_res := public.fn_family_join(v_code);
  if not coalesce((v_res ->> 'ok')::boolean, false) then
    raise exception 'join_family failed: %', v_res;
  end if;
end $$;

create table nour_test.kv (k text primary key, v text);
create or replace function nour_test.remember(p_k text, p_v text)
returns text language sql security definer set search_path = public as $$
  insert into nour_test.kv values (p_k, p_v) on conflict (k) do update set v = excluded.v returning v;
$$;
create or replace function nour_test.goal(p_k text)
returns uuid language sql stable security definer set search_path = public as $$
  select ((v::jsonb) ->> 'id')::uuid from nour_test.kv where k = p_k;
$$;
create or replace function nour_test.goal_rec(p_goal uuid)
returns public.family_goals language sql stable security definer set search_path = public as $$
  select * from public.family_goals where id = p_goal;
$$;
create or replace function nour_test.progress(p_goal uuid)
returns int language sql stable security definer set search_path = public as $$
  select progress from public.family_goals where id = p_goal;
$$;
create or replace function nour_test.milestones(p_goal uuid)
returns int[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(pct::int order by pct), '{}') from public.family_goal_milestones where goal_id = p_goal;
$$;
create or replace function nour_test.milestone_pushes(p_goal uuid)
returns int[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg((params ->> 'pct')::int order by (params ->> 'pct')::int), '{}')
    from public.push_outbox where kind = 'family_milestone' and collapse_key = 'goal_' || p_goal::text;
$$;
create or replace function nour_test.today()
returns date language sql stable as $$ select (now() at time zone 'utc')::date $$;

-- O owner, A and B members (all UTC). X outsider.
select nour_test.new_user('f0000000-0000-4000-8000-000000000001', 'Owner');
select nour_test.new_user('f0000000-0000-4000-8000-000000000002', 'Amina');
select nour_test.new_user('f0000000-0000-4000-8000-000000000003', 'Bakr');
select nour_test.new_user('f0000000-0000-4000-8000-0000000000ff', 'Outsider');
select nour_test.new_user('f0000000-0000-4000-8000-000000000004', 'Late Joiner');
insert into public.dhikrs (id, arabic_text, transcription_en, transcription_fr, translation_en, translation_fr, min_count, ajr)
values (990101, 'x', 'x', 'x', 'x', 'x', 33, 5),
       (990102, 'y', 'y', 'y', 'y', 'y', 1600, 5);

select nour_test.give_family('f0000000-0000-4000-8000-000000000001', now() + interval '1 year');
select nour_test.join_family('f0000000-0000-4000-8000-000000000001', 'f0000000-0000-4000-8000-000000000002');
reset role;
select nour_test.join_family('f0000000-0000-4000-8000-000000000001', 'f0000000-0000-4000-8000-000000000003');
reset role;

-- ===========================================================================
-- 1. Creation rules
-- ===========================================================================
select nour_test.login('f0000000-0000-4000-8000-000000000002');
select throws_ok($$select public.fn_family_create_goal('family_quiz')$$, 'not_family_owner', 'a member cannot create goals');
reset role;

select nour_test.login('f0000000-0000-4000-8000-000000000001');
select nour_test.remember('quiz', public.fn_family_create_goal('family_quiz')::text);
select is((nour_test.goal_rec(nour_test.goal('quiz'))).target, 9,
  'target frozen at creation = target_per_member (3) × members (3)');
select is((nour_test.goal_rec(nour_test.goal('quiz'))).ends_at, now() + interval '7 days',
  'ends_at = now() + duration');
select throws_ok($$select public.fn_family_create_goal('family_quiz')$$, 'family_goal_duplicate', 'no two active goals of the same kind');
select nour_test.remember('dhikr', public.fn_family_create_goal('family_dhikr')::text);
select nour_test.remember('dua',   public.fn_family_create_goal('family_daily_dua')::text);
select throws_ok($$select public.fn_family_create_goal('family_quran')$$, 'family_goal_limit', 'max 3 active goals');
select throws_ok($$select public.fn_family_create_goal('nope')$$, 'invalid_goal', 'unknown kind → invalid_goal');
reset role;

select is((select count(*)::int from public.push_outbox
            where kind = 'family_goal_started' and collapse_key = 'goal_' || nour_test.goal('quiz')
              and user_ids @> array['f0000000-0000-4000-8000-000000000002', 'f0000000-0000-4000-8000-000000000003']::uuid[]
              and not user_ids @> array['f0000000-0000-4000-8000-000000000001'::uuid]), 1,
  'outbox: family_goal_started → the members (not the owner who created it)');

-- A later join does not change the frozen target.
select nour_test.join_family('f0000000-0000-4000-8000-000000000001', 'f0000000-0000-4000-8000-000000000004');
reset role;
select is((select target from public.family_goals where id = nour_test.goal('quiz')), 9, 'target unchanged after a new member joins');

-- ===========================================================================
-- 2. Quiz: +1 per play, milestones once each
-- ===========================================================================
select nour_test.login('f0000000-0000-4000-8000-000000000002');                          -- Amina plays
insert into public.quiz_plays (user_id) values ('f0000000-0000-4000-8000-000000000002');
select is(nour_test.progress(nour_test.goal('quiz')), 1, 'a quiz play adds 1');
select is(nour_test.milestones(nour_test.goal('quiz')), '{}'::int[], '1/9: no milestone yet');
insert into public.quiz_plays (user_id) values ('f0000000-0000-4000-8000-000000000002');
insert into public.quiz_plays (user_id) values ('f0000000-0000-4000-8000-000000000002');
select is(nour_test.progress(nour_test.goal('quiz')), 3, 'quiz is not per-day: 3 plays the same day count 3');
select is(nour_test.milestones(nour_test.goal('quiz')), array[25], '3/9 = 33 %: milestone 25');
reset role;
select is((select amount from public.family_goal_contributions
            where goal_id = nour_test.goal('quiz') and user_id = 'f0000000-0000-4000-8000-000000000002'
              and day = nour_test.today()), 3, 'contribution row sums the plays of the day');

select nour_test.login('f0000000-0000-4000-8000-000000000003');                          -- Bakr plays
insert into public.quiz_plays (user_id) values ('f0000000-0000-4000-8000-000000000003');
insert into public.quiz_plays (user_id) values ('f0000000-0000-4000-8000-000000000003');
select is(nour_test.milestones(nour_test.goal('quiz')), array[25, 50], '5/9 = 56 %: milestone 50');
insert into public.quiz_plays (user_id) values ('f0000000-0000-4000-8000-000000000003');
select is(nour_test.milestones(nour_test.goal('quiz')), array[25, 50], '6/9 = 67 %: nothing new');
insert into public.quiz_plays (user_id) values ('f0000000-0000-4000-8000-000000000003');
select is(nour_test.milestones(nour_test.goal('quiz')), array[25, 50, 75], '7/9 = 78 %: milestone 75');
insert into public.quiz_plays (user_id) values ('f0000000-0000-4000-8000-000000000003');
insert into public.quiz_plays (user_id) values ('f0000000-0000-4000-8000-000000000003');
select is(nour_test.progress(nour_test.goal('quiz')), 9, '9/9 reached');
select is(nour_test.milestones(nour_test.goal('quiz')), array[25, 50, 75, 100], 'milestone 100');
insert into public.quiz_plays (user_id) values ('f0000000-0000-4000-8000-000000000003');
select is(nour_test.progress(nour_test.goal('quiz')), 9, 'a completed goal does not move any more');
reset role;

select is((select row(status, completed_at = now())::text from public.family_goals where id = nour_test.goal('quiz')),
  '(completed,t)', 'goal completed, completed_at set');
select is(nour_test.milestone_pushes(nour_test.goal('quiz')), array[25, 50, 75, 100],
  'exactly one outbox row per milestone');
select is((select count(*)::int from public.push_outbox
            where kind = 'family_milestone' and collapse_key = 'goal_' || nour_test.goal('quiz')
              and template = 'family_goal_milestone'
              and user_ids @> array['f0000000-0000-4000-8000-000000000001', 'f0000000-0000-4000-8000-000000000002',
                                    'f0000000-0000-4000-8000-000000000003', 'f0000000-0000-4000-8000-000000000004']::uuid[]
              and cardinality(user_ids) = 4), 4,
  'each milestone push goes to every member, owner included');
select is((select count(*)::int from public.push_outbox
            where kind = 'family_milestone' and collapse_key = 'goal_' || nour_test.goal('quiz')
              and (params::text like '%f0000000%' or params::text like '%Amina%')), 0,
  'milestone pushes carry no names or user ids');

-- Milestones are idempotent even if the tracker is called again around a threshold.
select public.fn_family_goal_track('f0000000-0000-4000-8000-000000000003', 'family_quiz', 1, nour_test.today());
select is(nour_test.milestone_pushes(nour_test.goal('quiz')), array[25, 50, 75, 100], 'no duplicate milestone pushes');

-- ===========================================================================
-- 3. Dhikr reps (ajr_log source = dhikr, + min_count per set)
-- ===========================================================================
select nour_test.login('f0000000-0000-4000-8000-000000000002');
insert into public.dhikr_progress (user_id, dhikr_id, current_count, progress_date)
values ('f0000000-0000-4000-8000-000000000002', 990101, 66, nour_test.today());
select is(nour_test.progress(nour_test.goal('dhikr')), 66, 'dhikr: 2 completed sets of 33 → +66 reps');
reset role;
select is((select target from public.family_goals where id = nour_test.goal('dhikr')), 3000, 'dhikr target 1000 × 3');
-- One set of a 1600-rep dhikr crosses two thresholds in one step: 66 → 1666 (55 %).
insert into public.ajr_log (user_id, earned_ajr, source, source_id, earned_on)
values ('f0000000-0000-4000-8000-000000000003', 5, 'dhikr', 990102, nour_test.today());
select is(nour_test.progress(nour_test.goal('dhikr')), 1666, 'dhikr: +1600 in one step');
select is(nour_test.milestones(nour_test.goal('dhikr')), array[25, 50], 'one step over two thresholds → both milestones');
select is(nour_test.milestone_pushes(nour_test.goal('dhikr')), array[25, 50], '... and one push each');
select is((select progress from public.family_goals where id = nour_test.goal('quiz')), 9, 'other kinds are untouched');

-- ===========================================================================
-- 4. Per-day kinds: once per user per day
-- ===========================================================================
select nour_test.login('f0000000-0000-4000-8000-000000000002');
select is(public.fn_award_daily_dua_ajr(), 5::bigint, 'Amina does the daily dua');
select is(nour_test.progress(nour_test.goal('dua')), 1, 'daily dua: +1');
reset role;
insert into public.ajr_log (user_id, earned_ajr, source, source_id, earned_on)
values ('f0000000-0000-4000-8000-000000000002', 5, 'dua', null, nour_test.today());
select is(nour_test.progress(nour_test.goal('dua')), 1, 'daily dua: a second row the same day does not count');
insert into public.ajr_log (user_id, earned_ajr, source, source_id, earned_on)
values ('f0000000-0000-4000-8000-000000000002', 5, 'dua', null, nour_test.today() - 1);
select is(nour_test.progress(nour_test.goal('dua')), 2, 'daily dua: another day counts');
insert into public.ajr_log (user_id, earned_ajr, source, source_id, earned_on)
values ('f0000000-0000-4000-8000-000000000003', 5, 'dua', null, nour_test.today());
select is(nour_test.progress(nour_test.goal('dua')), 3, 'daily dua: another member the same day counts');
insert into public.ajr_log (user_id, earned_ajr, source, source_id, earned_on)
values ('f0000000-0000-4000-8000-000000000002', 5, 'dua', 1, nour_test.today() - 3);
select is(nour_test.progress(nour_test.goal('dua')), 3, 'a per-dua read (source_id not null) is not the daily dua');
select is((select count(*)::int from public.family_goal_contributions where goal_id = nour_test.goal('dua')), 3,
  'one contribution row per (user, day)');
select is((select sum(amount)::int from public.family_goal_contributions where goal_id = nour_test.goal('dua')), 3,
  'each per-day contribution is worth 1');

-- Qur'an (daily ayah): free a slot first (the quiz goal is completed).
select nour_test.login('f0000000-0000-4000-8000-000000000001');
select nour_test.remember('quran', public.fn_family_create_goal('family_quran')::text);
reset role;
select nour_test.login('f0000000-0000-4000-8000-000000000003');
select is(public.fn_award_daily_ayah_ajr(), 5::bigint, 'Bakr reads the daily ayah');
select is(public.fn_award_daily_ayah_ajr(), 5::bigint, '... twice (RPC dedupes)');
select is(nour_test.progress(nour_test.goal('quran')), 1, 'quran: +1 once per day');
reset role;

-- ===========================================================================
-- 5. A broken goal never fails the activity
-- ===========================================================================
create function nour_test.break_goal() returns trigger language plpgsql as $$
begin
  if old.kind in ('family_daily_dua', 'family_quran') then raise exception 'simulated broken goal'; end if;
  return new;
end $$;
create trigger trg_nour_test_broken_goal before update on public.family_goals
  for each row execute function nour_test.break_goal();

select lives_ok($$insert into public.ajr_log (user_id, earned_ajr, source, source_id, earned_on)
                  values ('f0000000-0000-4000-8000-000000000003', 5, 'dua', null, nour_test.today() - 1)$$,
  'broken goal: the ajr insert still succeeds');
select is((select count(*)::int from public.ajr_log
            where user_id = 'f0000000-0000-4000-8000-000000000003' and source = 'dua' and source_id is null
              and earned_on = nour_test.today() - 1), 1, 'broken goal: the ajr row is there');
select is(nour_test.progress(nour_test.goal('dua')), 3, 'broken goal: progress unchanged');
select is((select count(*)::int from public.family_goal_contributions
            where goal_id = nour_test.goal('dua') and user_id = 'f0000000-0000-4000-8000-000000000003'
              and day = nour_test.today() - 1), 0, 'broken goal: its partial work was rolled back (savepoint)');
select nour_test.login('f0000000-0000-4000-8000-000000000002');
select is(public.fn_award_daily_ayah_ajr(), 5::bigint, 'broken goal: the award RPC still succeeds');
reset role;
select is((select earned_ajr_count from public.profiles where id = 'f0000000-0000-4000-8000-000000000002') > 0, true,
  'broken goal: profile ajr total still updated');
drop trigger trg_nour_test_broken_goal on public.family_goals;

-- Missing source data (unknown dhikr id) is also harmless.
select lives_ok($$insert into public.ajr_log (user_id, earned_ajr, source, source_id, earned_on)
                  values ('f0000000-0000-4000-8000-000000000003', 5, 'dhikr', 987654321, nour_test.today())$$,
  'unknown dhikr id: the ajr insert still succeeds');
select is(nour_test.progress(nour_test.goal('dhikr')), 1666, 'unknown dhikr id: no progress');

-- ===========================================================================
-- 6. Ramadan (streak_counted false → true, inside the app_config window)
-- ===========================================================================
select nour_test.login('f0000000-0000-4000-8000-000000000001');
select throws_ok($$select public.fn_family_create_goal('family_ramadan')$$, 'family_goal_limit',
  'Ramadan blocked by the 3-goal limit first');
select lives_ok($$select public.fn_family_cancel_goal(nour_test.goal('dhikr'))$$, 'owner cancels a goal');
select throws_ok($$select public.fn_family_create_goal('family_ramadan')$$, 'ramadan_not_active',
  'outside the Ramadan window → ramadan_not_active');
reset role;
update public.app_config
   set value = jsonb_build_object('test', jsonb_build_array(nour_test.today() - 2, nour_test.today() + 5))
 where key = 'ramadan_dates';
select nour_test.login('f0000000-0000-4000-8000-000000000001');
select nour_test.remember('ramadan', public.fn_family_create_goal('family_ramadan')::text);
select is((nour_test.goal_rec(nour_test.goal('ramadan'))).ends_at,
  ((nour_test.today() + 6)::timestamp at time zone 'utc'), 'Ramadan goal ends at the end of the window (local)');
select is((nour_test.goal_rec(nour_test.goal('ramadan'))).target, 120, 'Ramadan target 30 × 4 members');
reset role;

insert into public.daily_activity (user_id, activity_date)
values ('f0000000-0000-4000-8000-000000000002', nour_test.today()),
       ('f0000000-0000-4000-8000-000000000002', nour_test.today() - 1),
       ('f0000000-0000-4000-8000-000000000002', nour_test.today() - 10)
on conflict (user_id, activity_date) do update set streak_counted = false;
update public.daily_activity set streak_counted = true
 where user_id = 'f0000000-0000-4000-8000-000000000002' and activity_date = nour_test.today();
select is(nour_test.progress(nour_test.goal('ramadan')), 1, 'Ramadan: streak counted today → +1');
update public.daily_activity set streak_counted = false
 where user_id = 'f0000000-0000-4000-8000-000000000002' and activity_date = nour_test.today();
update public.daily_activity set streak_counted = true
 where user_id = 'f0000000-0000-4000-8000-000000000002' and activity_date = nour_test.today();
select is(nour_test.progress(nour_test.goal('ramadan')), 1, 'Ramadan: the same day again does not count');
update public.daily_activity set streak_counted = true
 where user_id = 'f0000000-0000-4000-8000-000000000002' and activity_date = nour_test.today() - 1;
select is(nour_test.progress(nour_test.goal('ramadan')), 2, 'Ramadan: another day in the window counts');
update public.daily_activity set streak_counted = true
 where user_id = 'f0000000-0000-4000-8000-000000000002' and activity_date = nour_test.today() - 10;
select is(nour_test.progress(nour_test.goal('ramadan')), 2, 'Ramadan: a day outside the window does not count');

-- ===========================================================================
-- 7. No progress outside an active family / goal
-- ===========================================================================
insert into public.quiz_plays (user_id) values ('f0000000-0000-4000-8000-0000000000ff');
select is((select count(*)::int from public.family_goal_contributions
            where user_id = 'f0000000-0000-4000-8000-0000000000ff'), 0, 'outsiders never contribute');

select nour_test.give_family('f0000000-0000-4000-8000-000000000001', now() - interval '1 minute');
insert into public.ajr_log (user_id, earned_ajr, source, source_id, earned_on)
values ('f0000000-0000-4000-8000-000000000004', 5, 'dua', null, nour_test.today());
select is(nour_test.progress(nour_test.goal('dua')), 3, 'inactive family (owner expired): no progress');
select nour_test.give_family('f0000000-0000-4000-8000-000000000001', now() + interval '1 year');

update public.family_goals set ends_at = now() - interval '1 second' where id = nour_test.goal('dua');
select is(public.fn_family_goals_expire() >= 1, true, 'expiry job expires ended goals');
select is((select status from public.family_goals where id = nour_test.goal('dua')), 'expired', 'goal status expired');
insert into public.ajr_log (user_id, earned_ajr, source, source_id, earned_on)
values ('f0000000-0000-4000-8000-000000000004', 5, 'dua', null, nour_test.today() + 1);
select is(nour_test.progress(nour_test.goal('dua')), 3, 'expired goal: no progress');
select ok(not has_function_privilege('authenticated', 'public.fn_family_goal_track(uuid,text,integer,date)', 'execute')
          and not has_function_privilege('authenticated', 'public.fn_family_goals_expire()', 'execute'),
  'the progress engine is not client-callable');

-- ===========================================================================
-- 8. Contributions of members who leave stay in the goal (name hidden)
-- ===========================================================================
select nour_test.login('f0000000-0000-4000-8000-000000000002');
select public.fn_family_leave();
reset role;
select nour_test.login('f0000000-0000-4000-8000-000000000003');
select is((select (c ->> 'amount')::int
             from jsonb_array_elements(public.fn_family_goals(true)) g, jsonb_array_elements(g -> 'contributions') c
            where (g ->> 'id')::uuid = nour_test.goal('quiz') and c -> 'user_id' = 'null'::jsonb), 3,
  'an ex-member''s contribution is kept, anonymised');
select is((select (g ->> 'progress')::int from jsonb_array_elements(public.fn_family_goals(true)) g
            where (g ->> 'id')::uuid = nour_test.goal('quiz')), 9, 'goal progress is kept after a member leaves');
reset role;

select * from finish();
rollback;
