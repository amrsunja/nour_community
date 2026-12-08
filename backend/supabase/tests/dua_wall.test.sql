-- =============================================================================
-- Dua Wall (Devis AD202610-12 "Mur des Dua")
-- Migration under test: 20261208000000_dua_wall.sql
--
--   * posting is Premium only, one dua per local day (delete doesn't refund)
--   * free users can read the wall and say Ameen; one Ameen per user and dua
--   * Ameen notifies a Premium author through the push outbox (no duplicates)
--   * the 2nd report moves the dua to under_review and off the wall
--   * feed: viewer languages only, unseen first then seen-before-session,
--     own and reported duas hidden, anonymous author never exposed
--   * admin restore / remove, every decision logged; non-admins refused
--   * no direct table access for clients
--
-- Run: supabase test db
-- =============================================================================
begin;
create extension if not exists pgtap with schema extensions;
select plan(45);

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

create or replace function nour_test.login(p_user uuid, p_anonymous boolean default false)
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated', 'is_anonymous', p_anonymous)::text, true);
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
returns uuid language sql security definer as $$ select v::uuid from nour_test.kv where k = p_k; $$;
grant execute on all functions in schema nour_test to public;

-- Users: A premium author (fr), B premium author (fr), F free (fr), G free, M admin.
select nour_test.new_user('a0000000-0000-0000-0000-00000000000a', 'Amina');
select nour_test.new_user('b0000000-0000-0000-0000-00000000000b', 'Bilal');
select nour_test.new_user('f0000000-0000-0000-0000-00000000000f', 'Fatima');
select nour_test.new_user('90000000-0000-0000-0000-000000000009', 'Ghani');
select nour_test.new_user('e0000000-0000-0000-0000-00000000000e', 'Admin');
update public.profiles set is_admin = true where id = 'e0000000-0000-0000-0000-00000000000e';
select nour_test.give_premium('a0000000-0000-0000-0000-00000000000a');
select nour_test.give_premium('b0000000-0000-0000-0000-00000000000b');

-- ---------------------------------------------------------------------------
-- 1. Posting
-- ---------------------------------------------------------------------------
select nour_test.login('f0000000-0000-0000-0000-00000000000f');
select throws_ok($$select public.fn_dua_wall_post('May Allah help us', false, 'fr')$$,
  'P0001', 'premium_required', 'free user cannot post');
select is((public.fn_dua_wall_my_status() ->> 'is_premium')::boolean, false, 'my_status: free');

select nour_test.login('a0000000-0000-0000-0000-00000000000a', true);
select throws_ok($$select public.fn_dua_wall_post('May Allah help us', false, 'fr')$$,
  'P0001', 'account_required', 'anonymous session cannot post');

select nour_test.login('a0000000-0000-0000-0000-00000000000a');
select throws_ok($$select public.fn_dua_wall_post('  a ', false, 'fr')$$,
  'P0001', 'dua_invalid_length', 'too short');
select throws_ok($$select public.fn_dua_wall_post(repeat('x', 281), false, 'fr')$$,
  'P0001', 'dua_invalid_length', 'too long');
select is((public.fn_dua_wall_my_status() ->> 'posted_today')::boolean, false, 'not posted yet');
select nour_test.remember('a1', public.fn_dua_wall_post('Qu''Allah accorde la réussite', false, 'fr') ->> 'id');
select is((public.fn_dua_wall_my_status() ->> 'posted_today')::boolean, true, 'posted today');
select throws_ok($$select public.fn_dua_wall_post('Une deuxième dua', false, 'fr')$$,
  'P0001', 'dua_daily_limit', 'second dua the same day is refused');

select nour_test.login('b0000000-0000-0000-0000-00000000000b');
select nour_test.remember('b1', public.fn_dua_wall_post('Dua anonyme pour les malades', true, 'fr') ->> 'id');

select nour_test.logout();
select is((select language from public.dua_wall_posts where id = nour_test.recall('b1')), 'fr', 'language kept');

-- ---------------------------------------------------------------------------
-- 2. Delete doesn't refund the daily slot; edit rules
-- ---------------------------------------------------------------------------
select nour_test.login('b0000000-0000-0000-0000-00000000000b');
select is((public.fn_dua_wall_update(nour_test.recall('b1'), 'Dua anonyme pour tous les malades', true) ->> 'body'),
  'Dua anonyme pour tous les malades', 'author edits their dua');
select ok((public.fn_dua_wall_update(nour_test.recall('b1'), 'Dua anonyme pour tous les malades !', true) ->> 'edited_at') is not null,
  'edited_at set');
select nour_test.login('a0000000-0000-0000-0000-00000000000a');
select throws_ok(format($$select public.fn_dua_wall_update(%L, 'hacked text', false)$$, nour_test.recall('b1')),
  'P0001', 'dua_not_found', 'cannot edit someone else''s dua');
select throws_ok(format($$select public.fn_dua_wall_delete(%L)$$, nour_test.recall('b1')),
  'P0001', 'dua_not_found', 'cannot delete someone else''s dua');

-- ---------------------------------------------------------------------------
-- 3. Feed + anonymity + languages
-- ---------------------------------------------------------------------------
select nour_test.login('f0000000-0000-0000-0000-00000000000f');
select is((select count(*)::int from public.fn_dua_wall_feed(array['fr'], now())), 2, 'free user sees both fr duas');
select is((select count(*)::int from public.fn_dua_wall_feed(array['en'], now())), 0, 'other language hidden');
select is((select count(*)::int from public.fn_dua_wall_feed(array['xx','<script>'], now())), 0, 'garbage languages → en');
select ok((select author_name is null and author_avatar_url is null
             from public.fn_dua_wall_feed(array['fr'], now()) where id = nour_test.recall('b1')),
  'anonymous dua never exposes its author');
select is((select author_name from public.fn_dua_wall_feed(array['fr'], now()) where id = nour_test.recall('a1')),
  'Amina', 'public dua shows the author name');

select nour_test.login('a0000000-0000-0000-0000-00000000000a');
select ok(not exists (select 1 from public.fn_dua_wall_feed(array['fr'], now()) where id = nour_test.recall('a1')),
  'own dua is not on my wall');

-- Unseen first: F sees a1, then opens a new session → a1 comes after unseen b1.
select nour_test.login('f0000000-0000-0000-0000-00000000000f');
select lives_ok(format($$select public.fn_dua_wall_mark_seen(array[%L]::uuid[])$$, nour_test.recall('a1')), 'mark seen');
-- now() is frozen inside the test transaction: pretend it was seen an hour ago.
select nour_test.logout();
update public.dua_wall_views set seen_at = now() - interval '1 hour'
 where user_id = 'f0000000-0000-0000-0000-00000000000f' and dua_id = nour_test.recall('a1');
select nour_test.login('f0000000-0000-0000-0000-00000000000f');
select is((select seen from public.fn_dua_wall_feed(array['fr'], now() - interval '2 hours') where id = nour_test.recall('a1')),
  false, 'seen during this session: stays in the unseen segment');
select is((select array_agg(id::text || ':' || seen order by ord) from (
             select id, seen, row_number() over () as ord from public.fn_dua_wall_feed(array['fr'], now())) t),
  array[nour_test.recall('b1')::text || ':false', nour_test.recall('a1')::text || ':true'],
  'next session: unseen first, then seen');
select is((select count(*)::int from public.fn_dua_wall_feed(array['fr'], now(), true,
             now() + interval '1 day', 'ffffffff-ffff-ffff-ffff-ffffffffffff', 20)), 1, 'cursor in seen segment');
select is((select count(*)::int from public.fn_dua_wall_feed(array['fr'], now(), false, null, null, 1)), 1, 'limit respected');

-- ---------------------------------------------------------------------------
-- 4. Ameen
-- ---------------------------------------------------------------------------
select is((public.fn_dua_wall_ameen(nour_test.recall('a1')) ->> 'ameen_count')::int, 1, 'free user says Ameen');
select is((public.fn_dua_wall_ameen(nour_test.recall('a1')) ->> 'ameen_count')::int, 1, 'second Ameen is a no-op');
select nour_test.login('90000000-0000-0000-0000-000000000009');
select is((public.fn_dua_wall_ameen(nour_test.recall('a1')) ->> 'ameen_count')::int, 2, 'another user adds one');
select nour_test.login('a0000000-0000-0000-0000-00000000000a');
select throws_ok(format($$select public.fn_dua_wall_ameen(%L)$$, nour_test.recall('a1')),
  'P0001', 'cannot_ameen_own_dua', 'no Ameen on own dua');
select nour_test.logout();
select is((select count(*)::int from public.push_outbox
            where kind = 'dua_ameen' and user_ids = array['a0000000-0000-0000-0000-00000000000a'::uuid]),
  1, 'Premium author notified once while a push is pending (collapse per dua)');
select is((select count(*)::int from public.dua_wall_ameens where dua_id = nour_test.recall('a1')), 2, 'DB has 2 Ameen rows');

-- ---------------------------------------------------------------------------
-- 5. Reports → under review at 2
-- ---------------------------------------------------------------------------
select nour_test.login('f0000000-0000-0000-0000-00000000000f');
select throws_ok(format($$select public.fn_dua_wall_report(%L, 'bad_reason')$$, nour_test.recall('b1')),
  'P0001', 'invalid_report_reason', 'reason is validated');
select lives_ok(format($$select public.fn_dua_wall_report(%L, 'spam')$$, nour_test.recall('b1')), 'first report');
select ok(not exists (select 1 from public.fn_dua_wall_feed(array['fr'], now()) where id = nour_test.recall('b1')),
  'reporter no longer sees the dua');
select nour_test.login('90000000-0000-0000-0000-000000000009');
select ok(exists (select 1 from public.fn_dua_wall_feed(array['fr'], now()) where id = nour_test.recall('b1')),
  'still on the wall after 1 report');
select lives_ok(format($$select public.fn_dua_wall_report(%L, 'offensive', 'rude')$$, nour_test.recall('b1')), 'second report');
select ok(not exists (select 1 from public.fn_dua_wall_feed(array['fr'], now()) where id = nour_test.recall('b1')),
  'off the wall after 2 reports');
select nour_test.login('b0000000-0000-0000-0000-00000000000b');
select is((select (e ->> 'status') from jsonb_array_elements(public.fn_dua_wall_my_duas()) e
            where (e ->> 'id')::uuid = nour_test.recall('b1')), 'under_review', 'author sees In review');

-- ---------------------------------------------------------------------------
-- 6. Admin
-- ---------------------------------------------------------------------------
select nour_test.login('f0000000-0000-0000-0000-00000000000f');
select throws_ok($$select public.fn_admin_dua_wall_reports()$$, '42501', 'forbidden', 'non-admin refused');
select nour_test.login('e0000000-0000-0000-0000-00000000000e');
select is((select jsonb_array_length(public.fn_admin_dua_wall_reports())), 1, 'admin lists 1 dua under review');
select is((select jsonb_array_length(public.fn_admin_dua_wall_reports() -> 0 -> 'reports')), 2, 'with its 2 reports');
select lives_ok(format($$select public.fn_admin_dua_wall_decide(%L, 'restore', 'ok')$$, nour_test.recall('b1')), 'restore');
select nour_test.logout();
select is((select status::text || '/' || report_count from public.dua_wall_posts where id = nour_test.recall('b1')),
  'published/0', 'restored: published, counter reset');
select is((select count(*)::int from public.dua_wall_moderation_log where dua_id = nour_test.recall('b1')), 1, 'decision logged');

-- ---------------------------------------------------------------------------
-- 7. No direct table access
-- ---------------------------------------------------------------------------
select nour_test.login('a0000000-0000-0000-0000-00000000000a');
select throws_ok($$select * from public.dua_wall_posts$$, '42501', null, 'no direct select on posts');
select throws_ok($$insert into public.dua_wall_ameens (dua_id, user_id) values (gen_random_uuid(), auth.uid())$$,
  '42501', null, 'no direct insert on ameens');

select * from finish();
rollback;
