-- =============================================================================
-- P0 — ajr hardening (02_SECURITY_RULES.md §6, 07 §2.1)
-- Migration under test: 20261110000000_premium_p0_ajr_hardening.sql
--
--   P0.1  fn_award_daily_ayah_ajr / fn_award_daily_dua_ajr ignore p_ajr (5)
--   P0.2  fn_award_dua_ajr / fn_award_hadith_ajr: catalog value, unknown id
--         raises not_found and inserts nothing
--   P0.3  authenticated can't execute fn_mark_daily_activity /
--         fn_sync_daily_dhikr_totals (internal SECURITY DEFINER callers still work)
--   P0.4  dhikr_progress guard: ±1 local day window + count cap
--
-- Run: supabase test db
-- =============================================================================
begin;
create extension if not exists pgtap with schema extensions;
select plan(29);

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

-- Impersonate a user exactly like PostgREST does:
--   set local role authenticated; set local request.jwt.claims = '{"sub":...}'
create or replace function nour_test.login(p_user uuid, p_anonymous boolean default false)
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated', 'is_anonymous', p_anonymous)::text, true);
  perform set_config('role', 'authenticated', true);
end $$;

-- Fixtures: one user (UTC), a dhikr with min_count 33, a dua worth 7 ajr.
select nour_test.new_user('a0000000-0000-4000-8000-000000000001', 'P0 User', 0);
insert into public.dhikrs (id, arabic_text, transcription_en, transcription_fr, translation_en, translation_fr, min_count, ajr)
values (990001, 'x', 'x', 'x', 'x', 'x', 33, 5),
       (990002, 'y', 'y', 'y', 'y', 'y', 33, 5);
insert into public.duas (id, arabic_text, ajr) values (990001, 'test dua', 7);
delete from public.duas where id = 990099;
delete from public.hadiths where id = 990099;

-- ---------------------------------------------------------------------------
-- P0.1 — daily ayah / daily dua ignore the client value
-- ---------------------------------------------------------------------------
select nour_test.login('a0000000-0000-4000-8000-000000000001');

select is(public.fn_award_daily_ayah_ajr(100000), 5::bigint,
  'P0.1 fn_award_daily_ayah_ajr(100000) awards the server constant 5');
select is((select sum(earned_ajr)::int from public.ajr_log
            where user_id = 'a0000000-0000-4000-8000-000000000001' and source = 'ayah'), 5,
  'P0.1 exactly 5 ayah ajr were inserted');
select is(public.fn_award_daily_ayah_ajr(100000), 5::bigint,
  'P0.1 a second ayah award the same day inserts nothing');
select is(public.fn_award_daily_dua_ajr(100000), 5::bigint,
  'P0.1 fn_award_daily_dua_ajr(100000) awards the server constant 5');
select is((select count(*)::int from public.ajr_log
            where user_id = 'a0000000-0000-4000-8000-000000000001' and source = 'dua' and source_id is null), 1,
  'P0.1 one daily-dua row');
select ok((select quick_action_done from public.daily_activity
            where user_id = 'a0000000-0000-4000-8000-000000000001'
              and activity_date = (now() at time zone 'utc')::date),
  'P0.3 internal call to fn_mark_daily_activity still works from the award RPC');

-- ---------------------------------------------------------------------------
-- P0.2 — catalog value, unknown ids refused
-- ---------------------------------------------------------------------------
select throws_ok('select public.fn_award_dua_ajr(990099, 999)', 'P0002', 'not_found',
  'P0.2 fn_award_dua_ajr(<missing id>, 999) raises not_found');
select is((select count(*)::int from public.ajr_log
            where user_id = 'a0000000-0000-4000-8000-000000000001' and source = 'dua' and source_id = 990099), 0,
  'P0.2 ... and inserts nothing');
select is(public.fn_award_dua_ajr(990001, 999), 12::bigint,
  'P0.2 fn_award_dua_ajr(<real id>, 999) returns the dua total (5 daily + 7 catalog)');
select is((select earned_ajr from public.ajr_log
            where user_id = 'a0000000-0000-4000-8000-000000000001' and source = 'dua' and source_id = 990001), 7,
  'P0.2 the catalog ajr (7) is used, not the client value (999)');
select is(public.fn_award_dua_ajr(990001, 999), 12::bigint,
  'P0.2 the same dua is only rewarded once');
select throws_ok('select public.fn_award_hadith_ajr(990099, 999)', 'P0002', 'not_found',
  'P0.2 fn_award_hadith_ajr(<missing id>, 999) raises not_found');
select is((select count(*)::int from public.ajr_log
            where user_id = 'a0000000-0000-4000-8000-000000000001' and source = 'hadith'), 0,
  'P0.2 ... and inserts nothing');

-- ---------------------------------------------------------------------------
-- P0.3 — internal helpers are service-role only
-- ---------------------------------------------------------------------------
select throws_ok($$select public.fn_mark_daily_activity('a0000000-0000-4000-8000-000000000001', 'dhikr', current_date)$$,
  '42501', null, 'P0.3 authenticated cannot execute fn_mark_daily_activity');
select throws_ok($$select public.fn_sync_daily_dhikr_totals('a0000000-0000-4000-8000-000000000001', current_date)$$,
  '42501', null, 'P0.3 authenticated cannot execute fn_sync_daily_dhikr_totals');

reset role;
select ok(not has_function_privilege('anon', 'public.fn_mark_daily_activity(uuid,text,date)', 'execute')
          and not has_function_privilege('authenticated', 'public.fn_mark_daily_activity(uuid,text,date)', 'execute')
          and has_function_privilege('service_role', 'public.fn_mark_daily_activity(uuid,text,date)', 'execute'),
  'P0.3 fn_mark_daily_activity: no anon/authenticated, service_role yes');

-- ---------------------------------------------------------------------------
-- P0.4 — dhikr_progress guard
-- ---------------------------------------------------------------------------
select nour_test.login('a0000000-0000-4000-8000-000000000001');

select lives_ok($$insert into public.dhikr_progress (user_id, dhikr_id, current_count, progress_date)
                  values ('a0000000-0000-4000-8000-000000000001', 990001, 1000000, (now() at time zone 'utc')::date)$$,
  'P0.4 a client upsert with a huge count is accepted ...');
select is((select current_count from public.dhikr_progress
            where user_id = 'a0000000-0000-4000-8000-000000000001' and dhikr_id = 990001), 3300,
  'P0.4 ... but clamped to min_count × 100 (3300)');
select is((select count(*)::int from public.ajr_log
            where user_id = 'a0000000-0000-4000-8000-000000000001' and source = 'dhikr' and source_id = 990001), 100,
  'P0.4 the ajr trigger logs only 3300 / 33 = 100 sets');

update public.dhikr_progress set current_count = 1000000
 where user_id = 'a0000000-0000-4000-8000-000000000001' and dhikr_id = 990001;
select is((select current_count from public.dhikr_progress
            where user_id = 'a0000000-0000-4000-8000-000000000001' and dhikr_id = 990001), 3300,
  'P0.4 an UPDATE to 10^6 is clamped too');

update public.dhikr_progress set current_count = 0
 where user_id = 'a0000000-0000-4000-8000-000000000001' and dhikr_id = 990001;
select is((select current_count from public.dhikr_progress
            where user_id = 'a0000000-0000-4000-8000-000000000001' and dhikr_id = 990001), 0,
  'P0.4 decreases (reset button) are allowed');
select is((select count(*)::int from public.ajr_log
            where user_id = 'a0000000-0000-4000-8000-000000000001' and source = 'dhikr' and source_id = 990001), 100,
  'P0.4 a reset does not remove or re-award ajr');

select throws_ok($$insert into public.dhikr_progress (user_id, dhikr_id, current_count, progress_date)
                   values ('a0000000-0000-4000-8000-000000000001', 990002, 33, (now() at time zone 'utc')::date - 10)$$,
  '22023', 'invalid_progress_date', 'P0.4 a progress_date 10 days ago is rejected');
select throws_ok($$insert into public.dhikr_progress (user_id, dhikr_id, current_count, progress_date)
                   values ('a0000000-0000-4000-8000-000000000001', 990002, 33, (now() at time zone 'utc')::date + 2)$$,
  '22023', 'invalid_progress_date', 'P0.4 a progress_date 2 days ahead is rejected');
select lives_ok($$insert into public.dhikr_progress (user_id, dhikr_id, current_count, progress_date)
                  values ('a0000000-0000-4000-8000-000000000001', 990002, 33, (now() at time zone 'utc')::date - 1)$$,
  'P0.4 local day - 1 is tolerated (timezone drift)');
select lives_ok($$insert into public.dhikr_progress (user_id, dhikr_id, current_count, progress_date)
                  values ('a0000000-0000-4000-8000-000000000001', 990002, 33, (now() at time zone 'utc')::date + 1)$$,
  'P0.4 local day + 1 is tolerated (timezone drift)');

-- The window follows the server-stored offset (profiles.tz_offset_minutes).
reset role;
update public.profiles set tz_offset_minutes = 840 where id = 'a0000000-0000-4000-8000-000000000001';
select nour_test.login('a0000000-0000-4000-8000-000000000001');
select lives_ok($$insert into public.dhikr_progress (user_id, dhikr_id, current_count, progress_date)
                  values ('a0000000-0000-4000-8000-000000000001', 990001, 33, public.fn_local_date('a0000000-0000-4000-8000-000000000001') + 1)$$,
  'P0.4 the window is computed from profiles.tz_offset_minutes');

-- Cap multiplier is tunable in app_config.
reset role;
update public.profiles set tz_offset_minutes = 0 where id = 'a0000000-0000-4000-8000-000000000001';
update public.app_config set value = '2'::jsonb where key = 'dhikr_daily_cap_multiplier';
select nour_test.login('a0000000-0000-4000-8000-000000000001');
update public.dhikr_progress set current_count = 5000
 where user_id = 'a0000000-0000-4000-8000-000000000001' and dhikr_id = 990001
   and progress_date = (now() at time zone 'utc')::date;
select is((select current_count from public.dhikr_progress
            where user_id = 'a0000000-0000-4000-8000-000000000001' and dhikr_id = 990001
              and progress_date = (now() at time zone 'utc')::date), 66,
  'P0.4 app_config.dhikr_daily_cap_multiplier = 2 → cap 66');

-- Old app versions: the signatures did not change.
reset role;
select ok(to_regprocedure('public.fn_award_daily_ayah_ajr(integer)') is not null
          and to_regprocedure('public.fn_award_daily_dua_ajr(integer)') is not null
          and to_regprocedure('public.fn_award_dua_ajr(bigint,integer)') is not null
          and to_regprocedure('public.fn_award_hadith_ajr(bigint,integer)') is not null,
  'signatures kept for old app versions');

select * from finish();
rollback;
