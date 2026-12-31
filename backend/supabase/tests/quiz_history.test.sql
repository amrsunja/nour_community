-- =============================================================================
-- Quiz History (Devis AD202610-13)
-- Migration under test: 20261209000100_quiz_history.sql
--
--   * map: level states, reveal limit, energy, no correct answer leaked
--   * sequential unlock, Premium hard gate after the free levels
--   * energy: spent on a new attempt only, refilled from server time, 0 = refused
--   * answers checked one by one, in order, idempotent; resume keeps progress
--   * finish: pass score, stars, ajr credited once (improvements only), streak
--   * no direct table access for clients
--
-- Run: supabase test db
-- =============================================================================
begin;
create extension if not exists pgtap with schema extensions;
select plan(46);

create schema if not exists nour_test;
grant usage on schema nour_test to public;

create or replace function nour_test.new_user(p_id uuid, p_name text, p_tz int default 0)
returns uuid language plpgsql as $$
begin
  insert into auth.users (id, email, raw_user_meta_data)
  values (p_id, p_id::text || '@test.nour.local', jsonb_build_object('name', p_name));
  update public.profiles set tz_offset_minutes = p_tz, name = p_name where id = p_id;
  return p_id;
end $$;

create or replace function nour_test.login(p_user uuid)
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $$;

create or replace function nour_test.logout()
returns void language plpgsql as $$
begin
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims', '', true);
end $$;

create or replace function nour_test.give_premium(p_user uuid)
returns void language sql as $$
  select public.fn_rc_apply_snapshot(p_user, jsonb_build_object(
    'premium_expires_at', now() + interval '30 days',
    'product_id', 'nour_premium_annual', 'store', 'app_store', 'environment', 'SANDBOX',
    'period_type', 'normal', 'will_renew', true), 'evt_' || gen_random_uuid(), 'TEST');
$$;

create table nour_test.kv (k text primary key, v text);
grant all on nour_test.kv to public;
create or replace function nour_test.remember(p_k text, p_v text)
returns text language sql security definer as $$
  insert into nour_test.kv values (p_k, p_v) on conflict (k) do update set v = excluded.v returning v;
$$;
create or replace function nour_test.recall(p_k text)
returns text language sql security definer as $$ select v from nour_test.kv where k = p_k; $$;

-- Level id by (chapter, level) of the test universe.
create or replace function nour_test.level(p_chapter int, p_level int)
returns bigint language sql security definer as $$
  select l.id from public.qh_levels l join public.qh_chapters c on c.id = l.chapter_id
   where c.universe_id = 'qh_test' and c.number = p_chapter and l.number = p_level;
$$;

-- Plays a whole level as the logged-in user: answers `p_right` questions right
-- and the others wrong, then finishes. Returns the finish result.
create or replace function nour_test.play(p_level bigint, p_right int default 99)
returns jsonb language plpgsql as $$
declare
  v_start jsonb := public.fn_qh_start_level(p_level);
  v_attempt uuid := (v_start ->> 'attempt_id')::uuid;
  v_q jsonb;
  v_i int := 0;
  v_correct int;
begin
  for v_q in select value from jsonb_array_elements(v_start -> 'questions') loop
    v_i := v_i + 1;
    v_correct := nour_test.correct_of((v_q ->> 'id')::bigint);
    perform public.fn_qh_answer(v_attempt, (v_q ->> 'id')::bigint,
      case when v_i <= p_right then v_correct else (v_correct % 2) + 1 end);
  end loop;
  return public.fn_qh_finish(v_attempt);
end $$;
create or replace function nour_test.correct_of(p_question bigint)
returns int language sql security definer as $$
  select correct_option from public.qh_questions where id = p_question;
$$;
grant execute on all functions in schema nour_test to public;

-- Config used by the assertions below.
update public.app_config set value = '3'::jsonb   where key = 'quiz_history_free_levels';
update public.app_config set value = '3'::jsonb   where key = 'quiz_history_preview_levels';
update public.app_config set value = '3'::jsonb   where key = 'quiz_history_reveal_ahead';
update public.app_config set value = '3'::jsonb   where key = 'quiz_history_energy_max';
update public.app_config set value = '120'::jsonb where key = 'quiz_history_energy_refill_minutes';
update public.app_config set value = '60'::jsonb  where key = 'quiz_history_pass_percent';

-- Content: 2 chapters x 5 levels x 2 questions (5 ajr each => max 10, pass 6).
insert into public.qh_universes (id, title) values ('qh_test', '{"en": "Test"}');
insert into public.qh_chapters (universe_id, number, title, map)
select 'qh_test', c, jsonb_build_object('en', 'Chapter ' || c), '{"v": 1, "h": 1179}'::jsonb
  from generate_series(1, 2) c;
insert into public.qh_levels (chapter_id, number, title)
select c.id, l, jsonb_build_object('en', 'Level ' || l)
  from public.qh_chapters c, generate_series(1, 5) l where c.universe_id = 'qh_test';
insert into public.qh_questions (level_id, position, prompt, options, correct_option)
select l.id, p, '{"en": "Q"}', '[{"en": "a"}, {"en": "b"}, {"en": "c"}]', 2
  from public.qh_levels l join public.qh_chapters c on c.id = l.chapter_id, generate_series(1, 2) p
 where c.universe_id = 'qh_test';

select nour_test.new_user('f0000000-0000-0000-0000-00000000000f', 'Fatima');
select nour_test.new_user('a0000000-0000-0000-0000-00000000000a', 'Amina');
select nour_test.give_premium('a0000000-0000-0000-0000-00000000000a');

-- ---------------------------------------------------------------------------
-- 1. Map for a new free user
-- ---------------------------------------------------------------------------
select nour_test.login('f0000000-0000-0000-0000-00000000000f');
select nour_test.remember('map', public.fn_qh_map('qh_test')::text);
select is((nour_test.recall('map')::jsonb ->> 'total_levels')::int, 10, 'map: 10 playable levels');
select is((nour_test.recall('map')::jsonb ->> 'frontier')::int, 1, 'map: frontier is level 1');
select is((nour_test.recall('map')::jsonb ->> 'reveal_until')::int, 6, 'map: free + preview levels revealed');
select is((nour_test.recall('map')::jsonb -> 'energy' ->> 'energy')::int, 3, 'map: full energy');
select is((select string_agg(l ->> 'state', ',' order by (l ->> 'global_index')::int)
             from jsonb_array_elements(nour_test.recall('map')::jsonb -> 'chapters') c,
                  jsonb_array_elements(c -> 'levels') l),
  'current,locked,locked,premium,premium,premium,premium,premium,premium,premium', 'map: level states');
select ok(position('correct_option' in nour_test.recall('map')) = 0, 'map never contains answers');
select throws_ok($$select public.fn_qh_map('nope')$$, 'P0001', 'qh_universe_not_found', 'unknown universe');

-- ---------------------------------------------------------------------------
-- 2. Start, sequential unlock, resume, energy
-- ---------------------------------------------------------------------------
select throws_ok(format('select public.fn_qh_start_level(%s)', nour_test.level(1, 2)),
  'P0001', 'qh_level_locked', 'level 2 locked before level 1 is passed');
select nour_test.remember('s1', public.fn_qh_start_level(nour_test.level(1, 1))::text);
select is((nour_test.recall('s1')::jsonb -> 'energy' ->> 'energy')::int, 2, 'a new attempt costs 1 energy');
select is(jsonb_array_length(nour_test.recall('s1')::jsonb -> 'questions'), 2, 'attempt has the level questions');
select ok(position('correct_option' in nour_test.recall('s1')) = 0, 'unanswered questions hide the answer');
select nour_test.remember('a1', nour_test.recall('s1')::jsonb ->> 'attempt_id');
select nour_test.remember('q1', nour_test.recall('s1')::jsonb -> 'questions' -> 0 ->> 'id');
select nour_test.remember('q2', nour_test.recall('s1')::jsonb -> 'questions' -> 1 ->> 'id');

select throws_ok(format('select public.fn_qh_answer(%L, %s, 2)', nour_test.recall('a1'), nour_test.recall('q2')),
  'P0001', 'qh_invalid_answer', 'questions are answered in order');
select throws_ok(format('select public.fn_qh_answer(%L, %s, 4)', nour_test.recall('a1'), nour_test.recall('q1')),
  'P0001', 'qh_invalid_answer', 'option out of range');
select is((public.fn_qh_answer(nour_test.recall('a1')::uuid, nour_test.recall('q1')::bigint, 2) ->> 'correct')::boolean,
  true, 'right answer');
select is((public.fn_qh_answer(nour_test.recall('a1')::uuid, nour_test.recall('q1')::bigint, 1) ->> 'selected')::int,
  2, 'answering twice returns the stored answer');
select throws_ok(format('select public.fn_qh_finish(%L)', nour_test.recall('a1')),
  'P0001', 'qh_attempt_incomplete', 'cannot finish before the last answer');

select nour_test.remember('s1b', public.fn_qh_start_level(nour_test.level(1, 1))::text);
select is((nour_test.recall('s1b')::jsonb ->> 'resumed')::boolean, true, 'starting again resumes');
select is(nour_test.recall('s1b')::jsonb ->> 'attempt_id', nour_test.recall('a1'), 'same attempt');
select is((nour_test.recall('s1b')::jsonb -> 'energy' ->> 'energy')::int, 2, 'resuming is free');
select is((nour_test.recall('s1b')::jsonb ->> 'answered')::int, 1, 'resume at question 2');
select ok(nour_test.recall('s1b')::jsonb -> 'questions' -> 0 -> 'answer' ->> 'correct_option' = '2',
  'answered questions show their answer');
select is((public.fn_qh_map('qh_test') -> 'chapters' -> 0 -> 'levels' -> 0 -> 'attempt' ->> 'answered')::int, 1,
  'map shows "question 1/2"');

-- ---------------------------------------------------------------------------
-- 3. Finish: pass, stars, ajr credited once
-- ---------------------------------------------------------------------------
select is((public.fn_qh_answer(nour_test.recall('a1')::uuid, nour_test.recall('q2')::bigint, 2) ->> 'is_last')::boolean,
  true, 'last answer');
select nour_test.remember('f1', public.fn_qh_finish(nour_test.recall('a1')::uuid)::text);
select is((nour_test.recall('f1')::jsonb ->> 'passed')::boolean, true, 'level passed');
select is((nour_test.recall('f1')::jsonb ->> 'stars')::int, 3, 'all right = 3 stars');
select is((nour_test.recall('f1')::jsonb ->> 'awarded_ajr')::int, 10, '10 ajr credited');
select is((public.fn_qh_finish(nour_test.recall('a1')::uuid) ->> 'awarded_ajr')::int, 10, 'finish is idempotent');
select nour_test.logout();
select is((select sum(earned_ajr)::int from public.ajr_log
            where user_id = 'f0000000-0000-0000-0000-00000000000f' and source = 'quiz_history'), 10,
  'ajr_log credited once with source quiz_history');
select is((select quick_action_done from public.daily_activity
            where user_id = 'f0000000-0000-0000-0000-00000000000f' order by activity_date desc limit 1), true,
  'counts as the daily quick action (streak)');

select nour_test.login('f0000000-0000-0000-0000-00000000000f');
select is((nour_test.play(nour_test.level(1, 1)) ->> 'awarded_ajr')::int, 0, 'replaying a perfect level gives no ajr');
select is((nour_test.play(nour_test.level(1, 2), 1) ->> 'passed')::boolean, false, '5/10 ajr < pass 6: failed');
select is((public.fn_qh_map('qh_test') ->> 'frontier')::int, 2, 'failed level stays the frontier');

-- Energy is now 0 (3 new attempts): the next one is refused.
select throws_ok(format('select public.fn_qh_start_level(%s)', nour_test.level(1, 2)),
  'P0001', 'qh_no_energy', 'no energy left');
select ok((public.fn_qh_energy() ->> 'seconds_to_next')::int between 1 and 7200, 'countdown to the next energy');
select nour_test.logout();
update public.qh_energy set anchor_at = anchor_at - interval '2 hours 1 minute'
 where user_id = 'f0000000-0000-0000-0000-00000000000f';
select nour_test.login('f0000000-0000-0000-0000-00000000000f');
select is((public.fn_qh_energy() ->> 'energy')::int, 1, '+1 energy after 2 hours (server time)');

-- ---------------------------------------------------------------------------
-- 4. Premium gate
-- ---------------------------------------------------------------------------
select nour_test.logout();
update public.qh_energy set energy = 3 where user_id = 'f0000000-0000-0000-0000-00000000000f';
select nour_test.login('f0000000-0000-0000-0000-00000000000f');
select is((nour_test.play(nour_test.level(1, 2)) ->> 'stars')::int, 3, 'level 2 passed');
select is((nour_test.play(nour_test.level(1, 3)) -> 'next_level' ->> 'requires_premium')::boolean, true,
  'next level needs Premium');
select throws_ok(format('select public.fn_qh_start_level(%s)', nour_test.level(1, 4)),
  'P0001', 'premium_required', 'free user cannot start level 4');

select nour_test.login('a0000000-0000-0000-0000-00000000000a');
select lives_ok(format('select nour_test.play(%s)', nour_test.level(1, 1)), 'premium plays level 1');
select lives_ok(format('select nour_test.play(%s)', nour_test.level(1, 2)), 'premium plays level 2');
select lives_ok(format('select nour_test.play(%s)', nour_test.level(1, 3)), 'premium plays level 3');
select nour_test.logout();
update public.qh_energy set energy = 3 where user_id = 'a0000000-0000-0000-0000-00000000000a';
select nour_test.login('a0000000-0000-0000-0000-00000000000a');
select is((nour_test.play(nour_test.level(1, 4)) ->> 'passed')::boolean, true, 'premium passes level 4');
select is((public.fn_qh_map('qh_test') ->> 'reveal_until')::int, 7, 'clouds move: frontier 5 + 2 ahead');
select is((public.fn_qh_map('qh_test') -> 'chapters' -> 0 -> 'levels' -> 4 ->> 'state'), 'current',
  'premium: level 5 is current');

-- ---------------------------------------------------------------------------
-- 5. No direct table access
-- ---------------------------------------------------------------------------
select throws_ok($$select * from public.qh_questions$$, '42501', null, 'no direct select on questions');
select throws_ok($$update public.qh_energy set energy = 99$$, '42501', null, 'no direct write on energy');

select * from finish();
rollback;
