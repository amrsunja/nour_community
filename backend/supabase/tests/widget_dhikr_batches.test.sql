-- =============================================================================
-- Tasbih taps from the widget (docs/HOME_PREMIUM_WIDGETS_IMPLEMENTATION.md §3.2)
-- Migration under test: 20261227000100_widget_dhikr_batches.sql
--
-- Two calls at the same time: tests/concurrency/widget_dhikr_race.sh
-- Run: supabase test db
-- =============================================================================
begin;
create extension if not exists pgtap with schema extensions;
select plan(31);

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

create or replace function nour_test.today() returns date language sql as $$ select (now() at time zone 'utc')::date $$;
create or replace function nour_test.ajr(p_user uuid) returns int language sql as $$
  select coalesce(sum(earned_ajr), 0)::int from public.ajr_log where user_id = p_user and source = 'dhikr'
$$;

select nour_test.new_user('c0000000-0000-4000-8000-000000000001', 'Widget A');
select nour_test.new_user('c0000000-0000-4000-8000-000000000002', 'Widget B');
insert into public.dhikrs (id, arabic_text, transcription_en, transcription_fr, translation_en, translation_fr, min_count, ajr, is_active)
values (990001, 'x', 'x', 'x', 'x', 'x', 33, 5, true),
       (990002, 'y', 'y', 'y', 'y', 'y', 33, 5, false),
       (990003, 'z', 'z', 'z', 'z', 'z', 3, 5, true);

-- ---------------------------------------------------------------------------
-- Rights
-- ---------------------------------------------------------------------------
select ok(not has_function_privilege('anon', 'public.fn_widget_add_dhikr(uuid, bigint, date, integer)', 'execute'), 'anon cannot call it');
select ok(has_function_privilege('authenticated', 'public.fn_widget_add_dhikr(uuid, bigint, date, integer)', 'execute'), 'authenticated can');
select ok((select relrowsecurity from pg_class where oid = 'public.widget_dhikr_batches'::regclass), 'RLS is on');
select is((select count(*)::int from pg_policies where tablename = 'widget_dhikr_batches'), 0, 'no client policy');
select throws_ok($$select public.fn_widget_add_dhikr(gen_random_uuid(), 990001, nour_test.today(), 1)$$,
  '28000', 'not_authenticated', 'no session, no write');

select nour_test.login('c0000000-0000-4000-8000-000000000001');
select throws_ok($$select * from public.widget_dhikr_batches$$, '42501', null, 'a user cannot read the batches');
select throws_ok($$insert into public.widget_dhikr_batches values ('c0000000-0000-4000-8000-000000000001', gen_random_uuid())$$,
  '42501', null, 'a user cannot write them');

-- ---------------------------------------------------------------------------
-- Applied exactly once
-- ---------------------------------------------------------------------------
select is(public.fn_widget_add_dhikr('d0000000-0000-4000-8000-000000000001', 990001, nour_test.today(), 32),
  '{"status": "applied", "current_count": 32}'::jsonb, 'first batch');
select is(nour_test.ajr('c0000000-0000-4000-8000-000000000001'), 0, 'no ajr under the target');
select is(public.fn_widget_add_dhikr('d0000000-0000-4000-8000-000000000001', 990001, nour_test.today(), 32),
  '{"status": "duplicate", "current_count": 32}'::jsonb, 'the same batch twice adds nothing');
select is(public.fn_widget_add_dhikr('d0000000-0000-4000-8000-000000000002', 990001, nour_test.today(), 1),
  '{"status": "applied", "current_count": 33}'::jsonb, 'the next batch adds up');
select is(nour_test.ajr('c0000000-0000-4000-8000-000000000001'), 5, 'the target awards the catalog ajr');
select is(public.fn_widget_add_dhikr('d0000000-0000-4000-8000-000000000002', 990001, nour_test.today(), 1)->>'status',
  'duplicate', 'a retry after the reward');
select is(nour_test.ajr('c0000000-0000-4000-8000-000000000001'), 5, 'ajr is awarded once');
select ok((select dhikr_done from public.daily_activity
            where user_id = 'c0000000-0000-4000-8000-000000000001' and activity_date = nour_test.today()),
  'the day is marked for the streak');

-- The count of the app is never replaced.
select lives_ok($$update public.dhikr_progress set current_count = 50
  where user_id = 'c0000000-0000-4000-8000-000000000001' and dhikr_id = 990001 and progress_date = nour_test.today()$$, 'the app saves 50');
select is(public.fn_widget_add_dhikr('d0000000-0000-4000-8000-000000000003', 990001, nour_test.today(), 2)->>'current_count',
  '52', 'the batch is added to it');

-- ---------------------------------------------------------------------------
-- Limits
-- ---------------------------------------------------------------------------
select throws_ok($$select public.fn_widget_add_dhikr(gen_random_uuid(), 990001, nour_test.today(), 0)$$, '22023', 'invalid_delta', 'delta 0');
select throws_ok($$select public.fn_widget_add_dhikr(gen_random_uuid(), 990001, nour_test.today(), -5)$$, '22023', 'invalid_delta', 'negative delta');
select throws_ok($$select public.fn_widget_add_dhikr(gen_random_uuid(), 990001, nour_test.today(), 10001)$$, '22023', 'invalid_delta', 'huge delta');
select throws_ok($$select public.fn_widget_add_dhikr(null, 990001, nour_test.today(), 1)$$, '22023', 'invalid_batch', 'no batch id');
select throws_ok($$select public.fn_widget_add_dhikr(gen_random_uuid(), 990099, nour_test.today(), 1)$$, 'P0002', 'not_found', 'unknown dhikr');
select throws_ok($$select public.fn_widget_add_dhikr(gen_random_uuid(), 990002, nour_test.today(), 1)$$, 'P0002', 'not_found', 'inactive dhikr');
select is(public.fn_widget_add_dhikr(gen_random_uuid(), 990003, nour_test.today(), 9999)->>'current_count', '300',
  'the daily cap (target x 100) still applies');

-- ---------------------------------------------------------------------------
-- Days
-- ---------------------------------------------------------------------------
select is(public.fn_widget_add_dhikr('d0000000-0000-4000-8000-000000000010', 990001, nour_test.today() - 1, 4),
  '{"status": "applied", "current_count": 4}'::jsonb, 'yesterday is still accepted, on its own row');
select is(public.fn_widget_add_dhikr('d0000000-0000-4000-8000-000000000011', 990001, nour_test.today() - 2, 4)->>'status',
  'expired', 'two days ago is refused');
select is(public.fn_widget_add_dhikr('d0000000-0000-4000-8000-000000000012', 990001, nour_test.today() + 2, 4)->>'status',
  'expired', 'so is a date too far ahead');

-- ---------------------------------------------------------------------------
-- Two users
-- ---------------------------------------------------------------------------
select nour_test.login('c0000000-0000-4000-8000-000000000002');
select is(public.fn_widget_add_dhikr('d0000000-0000-4000-8000-000000000001', 990001, nour_test.today(), 3),
  '{"status": "applied", "current_count": 3}'::jsonb, 'batch ids are per user, and only the own row changes');

reset role;
select is((select count(*)::int from public.dhikr_progress where dhikr_id = 990001 and progress_date in (nour_test.today() - 2, nour_test.today() + 2)), 0,
  'an expired batch writes nothing');
select is((select count(*)::int from public.widget_dhikr_batches where batch_id in ('d0000000-0000-4000-8000-000000000011', 'd0000000-0000-4000-8000-000000000012')), 0,
  'and is not remembered');
select is((select current_count from public.dhikr_progress where user_id = 'c0000000-0000-4000-8000-000000000001' and dhikr_id = 990001 and progress_date = nour_test.today()), 52,
  'user A is untouched by user B');

select * from finish();
rollback;
