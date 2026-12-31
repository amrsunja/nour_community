-- =============================================================================
-- Family Pack — privacy (05_FAMILY_PACK.md §7, §8, F9, F11; 02 R5.x; 07 §2.1)
-- Migrations under test: 20261110000500_family_pack.sql, 20261110000600_family_goals.sql
--
--   * non-members get nothing: fn_family_overview → {group:null},
--     fn_family_leaderboard / fn_family_goals → not_family_member
--   * result keys / columns equal the whitelist (no email, no private data)
--   * owner-only fields are hidden from members
--   * no cross-family data; no direct table access for clients
--
-- Run: supabase test db
-- =============================================================================
begin;
create extension if not exists pgtap with schema extensions;
select plan(38);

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

-- Put p_member into p_owner's group through the real RPCs.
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
create or replace function nour_test.recall(p_k text)
returns text language sql stable security definer set search_path = public as $$
  select v from nour_test.kv where k = p_k;
$$;
create or replace function nour_test.keys(p jsonb)
returns text[] language sql immutable as $$
  select coalesce(array_agg(k order by k), '{}') from jsonb_object_keys(p) k;
$$;

-- Family A: OA (owner) + MA (member). Family B: OB + MB. X: outsider.
select nour_test.new_user('d0000000-0000-4000-8000-0000000000a1', 'Owner A');
select nour_test.new_user('d0000000-0000-4000-8000-0000000000a2', 'Member A');
select nour_test.new_user('d0000000-0000-4000-8000-0000000000b1', 'Owner B');
select nour_test.new_user('d0000000-0000-4000-8000-0000000000b2', 'Member B');
select nour_test.new_user('d0000000-0000-4000-8000-0000000000ff', 'Outsider');
update public.profiles set avatar_url = 'https://example.test/a2.png' where id = 'd0000000-0000-4000-8000-0000000000a2';

select nour_test.give_family('d0000000-0000-4000-8000-0000000000a1', now() + interval '1 year');
select nour_test.give_family('d0000000-0000-4000-8000-0000000000b1', now() + interval '1 year');
select nour_test.join_family('d0000000-0000-4000-8000-0000000000a1', 'd0000000-0000-4000-8000-0000000000a2');
reset role;
select nour_test.join_family('d0000000-0000-4000-8000-0000000000b1', 'd0000000-0000-4000-8000-0000000000b2');
reset role;

-- Activity so the payload has data: a goal with one contribution, ajr, a pending invite.
select nour_test.login('d0000000-0000-4000-8000-0000000000a1');
select public.fn_family_create_goal('family_quiz');
select public.fn_family_create_invite(true);
reset role;
insert into public.quiz_plays (user_id) values ('d0000000-0000-4000-8000-0000000000a2');
insert into public.ajr_log (user_id, earned_ajr, source) values ('d0000000-0000-4000-8000-0000000000a2', 10, 'manual');

-- ===========================================================================
-- Non-members
-- ===========================================================================
select nour_test.login('d0000000-0000-4000-8000-0000000000ff');
select is(public.fn_family_overview(), '{"group": null}'::jsonb, 'non-member: fn_family_overview → {group:null}');
select throws_ok($$select * from public.fn_family_leaderboard('week')$$, 'not_family_member',
  'non-member: fn_family_leaderboard(week) → not_family_member');
select throws_ok($$select * from public.fn_family_leaderboard('all')$$, 'not_family_member',
  'non-member: fn_family_leaderboard(all) → not_family_member');
select throws_ok($$select public.fn_family_goals(true)$$, 'not_family_member',
  'non-member: fn_family_goals → not_family_member');
select throws_ok($$select public.fn_family_create_goal('family_quiz')$$, 'not_family_owner',
  'non-member: fn_family_create_goal → not_family_owner');
select is((select count(*)::int from public.family_groups), 0, 'RLS: no direct read of family_groups');
select is((select count(*)::int from public.family_members), 0, 'RLS: no direct read of family_members');
select is((select count(*)::int from public.family_invites), 0, 'RLS: no direct read of family_invites (codes)');
select is((select count(*)::int from public.family_goals), 0, 'RLS: no direct read of family_goals');
select throws_ok('select count(*) from public.push_outbox', '42501', null, 'push_outbox is not readable by clients');
select is((select count(*)::int from public.family_join_attempts), 0, 'RLS: no direct read of family_join_attempts');
reset role;

-- ===========================================================================
-- Members: whitelisted payloads
-- ===========================================================================
select nour_test.login('d0000000-0000-4000-8000-0000000000a2');                          -- Member A
select nour_test.remember('ov_member', public.fn_family_overview()::text);
select is(nour_test.keys(nour_test.recall('ov_member')::jsonb),
  array['active_goals','group','me','members','pending_invites'], 'overview: top-level keys');
select is(nour_test.keys(nour_test.recall('ov_member')::jsonb -> 'group'),
  array['billing_issue','expires_at','id','is_active','name','owner_id','owner_name','seats_total','seats_used','will_renew'],
  'overview.group: whitelisted keys');
select is(nour_test.keys(nour_test.recall('ov_member')::jsonb -> 'me'),
  array['joined_at','role','user_id'], 'overview.me: whitelisted keys');
select is((select array_agg(distinct x order by x) from jsonb_array_elements(nour_test.recall('ov_member')::jsonb -> 'members') m,
                                         unnest(nour_test.keys(m)) x),
  array['ajr_today','ajr_week','avatar_url','current_streak','is_me','joined_at','name','role','today','user_id'],
  'overview.members[]: whitelisted keys (no email, no private data)');
select is((select array_agg(distinct x order by x) from jsonb_array_elements(nour_test.recall('ov_member')::jsonb -> 'members') m,
                                         unnest(nour_test.keys(m -> 'today')) x),
  array['dhikr_done','quick_action_done','streak_counted'], 'overview.members[].today: whitelisted keys');
select is((select array_agg(distinct x order by x) from jsonb_array_elements(nour_test.recall('ov_member')::jsonb -> 'active_goals') g,
                                         unnest(nour_test.keys(g)) x),
  array['completed_at','contributions','ends_at','id','kind','milestones','progress','starts_at','status','target'],
  'overview.active_goals[]: whitelisted keys');
select is((select array_agg(distinct x order by x)
             from jsonb_array_elements(nour_test.recall('ov_member')::jsonb -> 'active_goals') g,
                  jsonb_array_elements(g -> 'contributions') c, unnest(nour_test.keys(c)) x),
  array['amount','name','user_id'], 'overview.active_goals[].contributions[]: whitelisted keys');
select is((select count(*)::int from jsonb_array_elements(nour_test.recall('ov_member')::jsonb -> 'members')), 2,
  'member sees the 2 members of their own family');
select is((select array_agg((m ->> 'user_id') order by m ->> 'user_id')
             from jsonb_array_elements(nour_test.recall('ov_member')::jsonb -> 'members') m),
  array['d0000000-0000-4000-8000-0000000000a1', 'd0000000-0000-4000-8000-0000000000a2'],
  'no member of another family leaks into the overview');
select is(nour_test.recall('ov_member')::jsonb -> 'pending_invites', '[]'::jsonb,
  'members never see pending invite codes');
select is(nour_test.recall('ov_member')::jsonb #> '{group,expires_at}', 'null'::jsonb, 'members never see the owner''s expiry');
select is(nour_test.recall('ov_member')::jsonb #> '{group,will_renew}', 'null'::jsonb, 'members never see the owner''s renewal state');
select is(nour_test.recall('ov_member')::jsonb #> '{group,billing_issue}', 'false'::jsonb, 'members never see the owner''s billing issue');
select is(position('@test.nour.local' in nour_test.recall('ov_member')), 0, 'no email in the overview payload');
select is((select count(*)::int from public.profiles where id = 'd0000000-0000-4000-8000-0000000000a1'), 0,
  'members cannot read each other''s profiles row directly');

select is(pg_get_function_result('public.fn_family_leaderboard(text)'::regprocedure),
  'TABLE(rank integer, user_id uuid, name text, avatar_url text, ajr bigint, is_me boolean)',
  'leaderboard columns equal the whitelist');
select is((select array_agg(user_id::text order by user_id) from public.fn_family_leaderboard('all')),
  array['d0000000-0000-4000-8000-0000000000a1', 'd0000000-0000-4000-8000-0000000000a2'],
  'leaderboard only contains the caller''s family');
select throws_ok($$select * from public.fn_family_leaderboard('year')$$, 'invalid_period', 'unknown period → invalid_period');
select is(jsonb_array_length(public.fn_family_goals(true)), 1, 'members can list their family goals');
select is((select array_agg(distinct x order by x)
             from jsonb_array_elements(public.fn_family_goals(true)) g,
                  jsonb_array_elements(g -> 'contributions') c, unnest(nour_test.keys(c)) x),
  array['amount','name','user_id'], 'fn_family_goals contributions: whitelisted keys');
select throws_ok('select public.fn_family_create_invite(true)', 'not_family_owner', 'a member cannot create invites');
reset role;

select nour_test.login('d0000000-0000-4000-8000-0000000000b2');                          -- Member B
select is((select array_agg((m ->> 'user_id') order by m ->> 'user_id')
             from jsonb_array_elements(public.fn_family_overview() -> 'members') m),
  array['d0000000-0000-4000-8000-0000000000b1', 'd0000000-0000-4000-8000-0000000000b2'],
  'the other family only sees itself');
reset role;

-- ===========================================================================
-- Owner: owner-only fields
-- ===========================================================================
select nour_test.login('d0000000-0000-4000-8000-0000000000a1');
select nour_test.remember('ov_owner', public.fn_family_overview()::text);
select is(jsonb_array_length(nour_test.recall('ov_owner')::jsonb -> 'pending_invites'), 1, 'the owner sees pending invites');
select is((select array_agg(distinct x order by x)
             from jsonb_array_elements(nour_test.recall('ov_owner')::jsonb -> 'pending_invites') i, unnest(nour_test.keys(i)) x),
  array['code','expires_at','id'], 'overview.pending_invites[]: whitelisted keys');
select isnt(nour_test.recall('ov_owner')::jsonb #> '{group,expires_at}', 'null'::jsonb, 'the owner sees their expiry');
reset role;

-- ===========================================================================
-- Grants: every family RPC is closed to anon; internals closed to authenticated
-- ===========================================================================
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname like 'fn_family%'
              and has_function_privilege('anon', p.oid, 'execute')), 0,
  'anon cannot execute any fn_family_* function');
select is((select array_agg(p.proname::text order by p.proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.prosecdef
              and (p.proname like 'fn_family%' or p.proname like 'fn_push%')
              and has_function_privilege('authenticated', p.oid, 'execute')),
  array['fn_family_cancel_goal','fn_family_create_goal','fn_family_create_invite','fn_family_dissolve','fn_family_goals',
        'fn_family_join','fn_family_leaderboard','fn_family_leave','fn_family_overview','fn_family_preview_invite',
        'fn_family_remove_member','fn_family_rename','fn_family_revoke_invite'],
  'authenticated can execute exactly the client family RPCs (no internals, no outbox)');

select * from finish();
rollback;
