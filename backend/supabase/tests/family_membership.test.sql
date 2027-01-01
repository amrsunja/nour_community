-- =============================================================================
-- Family Pack — membership (05_FAMILY_PACK.md §1, §4, §5, §13; 07 §2.1)
-- Migration under test: 20261110000500_family_pack.sql
--
--   create invite → join → member premium; leave → not premium; full group →
--   family_full; second group → already_in_family; expired → invite_expired;
--   revoked → invite_invalid; rate limit after 5 failures; churn limit;
--   owner expiry → members not premium, renew → premium again; owner can't
--   leave; remove / dissolve; account deletion of the owner and of a member.
--
-- fn_family_join / fn_family_preview_invite return {ok:false,error} for
-- business failures (so the failed attempt row is kept); the other RPCs raise.
--
-- Run: supabase test db
-- =============================================================================
begin;
create extension if not exists pgtap with schema extensions;
select plan(131);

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

-- Owner's family subscription (premium + family_owner), via the real writer.
create or replace function nour_test.give_family(p_user uuid, p_exp timestamptz)
returns void language sql as $$
  select public.fn_rc_apply_snapshot(p_user, jsonb_build_object(
    'premium_expires_at', p_exp, 'family_owner_expires_at', p_exp,
    'product_id', 'nour_family_annual', 'store', 'app_store', 'environment', 'SANDBOX',
    'period_type', 'normal', 'will_renew', true), 'evt_' || gen_random_uuid(), 'TEST');
$$;

-- Tiny key/value store so values (invite codes) survive role switches.
create table nour_test.kv (k text primary key, v text);
create or replace function nour_test.remember(p_k text, p_v text)
returns text language sql security definer set search_path = public as $$
  insert into nour_test.kv values (p_k, p_v) on conflict (k) do update set v = excluded.v returning v;
$$;
create or replace function nour_test.recall(p_k text)
returns text language sql stable security definer set search_path = public as $$
  select v from nour_test.kv where k = p_k;
$$;
create or replace function nour_test.code(p_k text)
returns text language sql stable security definer set search_path = public as $$
  select (v::jsonb) ->> 'code' from nour_test.kv where k = p_k;
$$;
-- Server-side truth, readable while impersonating.
create or replace function nour_test.premium(p_user uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.fn_is_premium(p_user);
$$;
create or replace function nour_test.group_of(p_owner uuid)
returns uuid language sql stable security definer set search_path = public as $$
  select id from public.family_groups where owner_id = p_owner;
$$;

-- People
select nour_test.new_user('c0000000-0000-4000-8000-000000000001', 'Owner');
select nour_test.new_user('c0000000-0000-4000-8000-000000000002', 'Alice');
select nour_test.new_user('c0000000-0000-4000-8000-000000000003', 'Bilal');
select nour_test.new_user('c0000000-0000-4000-8000-000000000004', 'Chafia');
select nour_test.new_user('c0000000-0000-4000-8000-000000000005', 'Dawud');
select nour_test.new_user('c0000000-0000-4000-8000-000000000006', 'Elias');
select nour_test.new_user('c0000000-0000-4000-8000-000000000007', 'Fatima');
select nour_test.new_user('c0000000-0000-4000-8000-000000000008', 'Ghali');
select nour_test.new_user('c0000000-0000-4000-8000-000000000009', 'Rami');      -- rate limit
select nour_test.new_user('c0000000-0000-4000-8000-00000000000a', 'Anon');      -- anonymous session
select nour_test.new_user('c0000000-0000-4000-8000-000000000011', 'Owner Two');
select nour_test.new_user('c0000000-0000-4000-8000-000000000021', 'Owner Three');
select nour_test.new_user('c0000000-0000-4000-8000-000000000022', 'Member Three');
select nour_test.new_user('c0000000-0000-4000-8000-000000000031', 'Owner Four');
select nour_test.new_user('c0000000-0000-4000-8000-000000000032', 'Member Four');

-- ===========================================================================
-- 1. Group creation from the family_owner entitlement (F3)
-- ===========================================================================
select nour_test.give_family('c0000000-0000-4000-8000-000000000001', now() + interval '1 year');
select nour_test.give_family('c0000000-0000-4000-8000-000000000011', now() + interval '1 year');

select isnt(nour_test.group_of('c0000000-0000-4000-8000-000000000001'), null::uuid,
  'family_owner becoming active creates a group');
select is((select role from public.family_members where user_id = 'c0000000-0000-4000-8000-000000000001'),
  'owner', 'the owner is a member row with role owner');
select is((select count(*)::int from public.family_events
            where group_id = nour_test.group_of('c0000000-0000-4000-8000-000000000001') and type = 'created'),
  1, 'event created');
select nour_test.give_family('c0000000-0000-4000-8000-000000000001', now() + interval '1 year');
select is((select count(*)::int from public.family_groups where owner_id = 'c0000000-0000-4000-8000-000000000001'),
  1, 'a renewal does not create a second group');

-- ===========================================================================
-- 2. Invite → preview → join → premium
-- ===========================================================================
select nour_test.login('c0000000-0000-4000-8000-000000000001');
select nour_test.remember('inv1', public.fn_family_create_invite()::text);
select ok(nour_test.code('inv1') ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$', 'invite code: 6 chars from the unambiguous alphabet');
select is((nour_test.recall('inv1')::jsonb ->> 'expires_at')::timestamptz, now() + interval '48 hours',
  'invite valid for 48 h');
select is(public.fn_family_create_invite() ->> 'code', nour_test.code('inv1'),
  'creating again without p_force_new returns the pending invite');
reset role;

select nour_test.login('c0000000-0000-4000-8000-000000000002');                           -- Alice
select nour_test.remember('preview1', public.fn_family_preview_invite(
  lower(substr(nour_test.code('inv1'), 1, 3) || '-' || substr(nour_test.code('inv1'), 4)))::text);
select is((nour_test.recall('preview1')::jsonb ->> 'ok')::boolean, true,
  'preview accepts a lower-case dashed code (k7q-2mx)');
select is((nour_test.recall('preview1')::jsonb #>> '{data,owner_name}'), 'Owner', 'preview shows the owner name');
select is((nour_test.recall('preview1')::jsonb #>> '{data,seats_left}')::int, 4, 'preview: 4 seats left');
select is((select array_agg(k order by k) from jsonb_object_keys(nour_test.recall('preview1')::jsonb -> 'data') k),
  array['code','expires_at','group_name','member_count','my_status','owner_avatar_url','owner_name','seats_left'],
  'preview payload keys are whitelisted (names + avatar only)');

select nour_test.remember('join_a', public.fn_family_join(
  lower(substr(nour_test.code('inv1'), 1, 3) || '-' || substr(nour_test.code('inv1'), 4)))::text);
select is((nour_test.recall('join_a')::jsonb ->> 'ok')::boolean, true, 'join with a valid code succeeds');
select is((nour_test.recall('join_a')::jsonb #>> '{data,group,id}')::uuid,
  nour_test.group_of('c0000000-0000-4000-8000-000000000001'), 'join returns the overview of the joined group');
select is((nour_test.recall('join_a')::jsonb #>> '{data,me,role}'), 'member', 'joined as member');
select is(nour_test.premium('c0000000-0000-4000-8000-000000000002'), true, 'member is premium (fn_is_premium)');
select is(public.fn_current_user_is_premium(), true, 'member is premium (fn_current_user_is_premium)');
select is((select row(is_premium, source, family_group_id)::text from public.user_entitlements),
  row(true, 'family', nour_test.group_of('c0000000-0000-4000-8000-000000000001'))::text,
  'member cache: premium via family');
reset role;

select is((select row(status, accepted_by)::text from public.family_invites
            where code = nour_test.code('inv1')),
  '(accepted,c0000000-0000-4000-8000-000000000002)', 'invite marked accepted by the member');
select is((select count(*)::int from public.family_events
            where type = 'joined' and user_id = 'c0000000-0000-4000-8000-000000000002'), 1, 'event joined');
select is((select count(*)::int from public.push_outbox
            where kind = 'family_member_joined' and user_ids = array['c0000000-0000-4000-8000-000000000001'::uuid]
              and params ->> 'name' = 'Alice'), 1, 'outbox: family_member_joined → owner');
select is((select count(*)::int from public.family_join_attempts
            where user_id = 'c0000000-0000-4000-8000-000000000002' and success), 2,
  'successful preview + join recorded as successful attempts');

-- ===========================================================================
-- 3. Single use, one group per user, own family, anonymous
-- ===========================================================================
select nour_test.login('c0000000-0000-4000-8000-000000000003');                           -- Bilal
select is(public.fn_family_join(nour_test.code('inv1')) ->> 'error', 'invite_invalid', 'an accepted code is single-use');
select is(public.fn_family_preview_invite(nour_test.code('inv1')) ->> 'error', 'invite_invalid', 'preview of a used code → invite_invalid');
reset role;

select nour_test.login('c0000000-0000-4000-8000-000000000011');                           -- Owner Two
select nour_test.remember('inv_o2', public.fn_family_create_invite()::text);
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000001');
select nour_test.remember('inv2', public.fn_family_create_invite(true)::text);
select isnt(nour_test.code('inv2'), nour_test.code('inv1'), 'p_force_new creates a new code');
select is(public.fn_family_join(nour_test.code('inv2')) ->> 'error', 'cannot_join_own_family', 'owner cannot join own family');
reset role;

select nour_test.login('c0000000-0000-4000-8000-000000000002');                           -- Alice (member of Owner)
select is(public.fn_family_join(nour_test.code('inv_o2')) ->> 'error', 'already_in_family', 'second group → already_in_family');
select is(public.fn_family_join(nour_test.code('inv2')) ->> 'error', 'already_member', 'same group again → already_member');
select is(public.fn_family_preview_invite(nour_test.code('inv_o2')) #>> '{data,my_status}', 'in_other_family',
  'preview flags in_other_family');
reset role;

select nour_test.login('c0000000-0000-4000-8000-00000000000a', true);                     -- anonymous session
select is(public.fn_family_join(nour_test.code('inv2')) ->> 'error', 'account_required', 'anonymous user → account_required');
select is(public.fn_family_preview_invite(nour_test.code('inv2')) ->> 'error', 'account_required', 'anonymous preview → account_required');
reset role;
select is((select status from public.family_invites where code = nour_test.code('inv2')), 'pending',
  'refused joins leave the invite pending');

-- ===========================================================================
-- 4. Expiry and revocation
-- ===========================================================================
update public.family_invites set expires_at = now() - interval '1 minute' where code = nour_test.code('inv2');
select nour_test.login('c0000000-0000-4000-8000-000000000007');                           -- Fatima
select is(public.fn_family_preview_invite(nour_test.code('inv2')) ->> 'error', 'invite_expired', 'preview of an expired code → invite_expired');
select is(public.fn_family_join(nour_test.code('inv2')) ->> 'error', 'invite_expired', 'expired code → invite_expired');
reset role;
select is((select status from public.family_invites where code = nour_test.code('inv2')), 'expired',
  'the expired invite is marked expired (committed, not rolled back)');
select nour_test.login('c0000000-0000-4000-8000-000000000007');
select is(public.fn_family_join(nour_test.code('inv2')) ->> 'error', 'invite_expired', 'an already-expired code → invite_expired');
reset role;

select nour_test.login('c0000000-0000-4000-8000-000000000001');
select nour_test.remember('inv3', public.fn_family_create_invite(true)::text);
select lives_ok($$select public.fn_family_revoke_invite((nour_test.recall('inv3')::jsonb ->> 'invite_id')::uuid)$$,
  'owner revokes an invite');
select throws_ok($$select public.fn_family_revoke_invite((nour_test.recall('inv3')::jsonb ->> 'invite_id')::uuid)$$,
  'invite_invalid', 'revoking twice → invite_invalid');
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000007');
select is(public.fn_family_join(nour_test.code('inv3')) ->> 'error', 'invite_invalid', 'revoked code → invite_invalid');
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000002');
select throws_ok($$select public.fn_family_revoke_invite((nour_test.recall('inv_o2')::jsonb ->> 'invite_id')::uuid)$$,
  'not_family_owner', 'a member cannot revoke invites');
reset role;

-- ===========================================================================
-- 5. Rate limit: ≥ 5 failures in 15 min → too_many_attempts (even with a valid code)
-- ===========================================================================
select nour_test.login('c0000000-0000-4000-8000-000000000001');
select nour_test.remember('inv4', public.fn_family_create_invite(true)::text);
reset role;

select nour_test.login('c0000000-0000-4000-8000-000000000009');                           -- Rami
select is(public.fn_family_join('AAAAAA') ->> 'error', 'invite_invalid', 'failure 1/5 (unknown code)');
select is(public.fn_family_join('BBBBBB') ->> 'error', 'invite_invalid', 'failure 2/5 (unknown code)');
select is(public.fn_family_join('not a code') ->> 'error', 'invite_invalid', 'failure 3/5 (bad format)');
select is(public.fn_family_preview_invite('CCCCCC') ->> 'error', 'invite_invalid', 'failure 4/5 (preview counts too)');
select is(public.fn_family_join('DDDDDD') ->> 'error', 'invite_invalid', 'failure 5/5');
select is(public.fn_family_join(nour_test.code('inv4')) ->> 'error', 'too_many_attempts', '6th attempt (valid code) → too_many_attempts');
select is(public.fn_family_preview_invite(nour_test.code('inv4')) ->> 'error', 'too_many_attempts', 'preview is rate limited too');
reset role;
select is((select count(*)::int from public.family_join_attempts
            where user_id = 'c0000000-0000-4000-8000-000000000009' and not success), 5,
  'the 5 failed attempts were kept (no raise → no rollback)');
select is((select count(*)::int from public.family_members where user_id = 'c0000000-0000-4000-8000-000000000009'), 0,
  'rate-limited user did not join');
-- Older failures fall out of the 15 min window (but still count for 24 h).
update public.family_join_attempts set attempted_at = now() - interval '16 minutes'
 where user_id = 'c0000000-0000-4000-8000-000000000009';
select nour_test.login('c0000000-0000-4000-8000-000000000009');
select is(public.fn_family_preview_invite(nour_test.code('inv4')) ->> 'ok', 'true', 'after 15 min the user may try again');
reset role;
insert into public.family_join_attempts (user_id, attempted_at, success)
select 'c0000000-0000-4000-8000-000000000009', now() - interval '2 hours', false from generate_series(1, 15);
select nour_test.login('c0000000-0000-4000-8000-000000000009');
select is(public.fn_family_join(nour_test.code('inv4')) ->> 'error', 'too_many_attempts', '≥ 20 failures in 24 h → too_many_attempts');
reset role;

-- ===========================================================================
-- 6. Leave (F5): free immediately; owner can't leave
-- ===========================================================================
select nour_test.login('c0000000-0000-4000-8000-000000000002');                           -- Alice
select lives_ok('select public.fn_family_leave()', 'member leaves');
select is(nour_test.premium('c0000000-0000-4000-8000-000000000002'), false, 'after leaving: fn_is_premium false in the same request');
select is(public.fn_current_user_is_premium(), false, 'after leaving: fn_current_user_is_premium false');
select is((select row(is_premium, source)::text from public.user_entitlements), '(f,none)', 'after leaving: cache refreshed');
select throws_ok('select public.fn_family_leave()', 'not_family_member', 'leaving twice → not_family_member');
select is(public.fn_family_overview() -> 'group', 'null'::jsonb, 'ex-member overview → {group:null}');
reset role;
select is((select count(*)::int from public.family_events
            where type = 'left' and user_id = 'c0000000-0000-4000-8000-000000000002'), 1, 'event left');
select is((select count(*)::int from public.push_outbox
            where kind = 'family_member_left' and user_ids = array['c0000000-0000-4000-8000-000000000001'::uuid]
              and params ->> 'name' = 'Alice'), 1, 'outbox: family_member_left → owner');

select nour_test.login('c0000000-0000-4000-8000-000000000001');
select throws_ok('select public.fn_family_leave()', 'owner_cannot_leave', 'the owner cannot leave (F13)');
reset role;

-- ===========================================================================
-- 7. Seats (F1): 1 owner + 4 members
-- ===========================================================================
select nour_test.login('c0000000-0000-4000-8000-000000000003');                           -- Bilal
select is(public.fn_family_join(nour_test.code('inv4')) ->> 'ok', 'true', 'Bilal joins');
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000001');
select nour_test.remember('inv5', public.fn_family_create_invite(true)::text);
select nour_test.remember('inv6', public.fn_family_create_invite(true)::text);
select nour_test.remember('inv7', public.fn_family_create_invite(true)::text);
select throws_ok('select public.fn_family_create_invite(true)', 'family_full',
  'members + pending invites = 5 → create_invite raises family_full');
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000004');
select is(public.fn_family_join(nour_test.code('inv5')) ->> 'ok', 'true', 'Chafia joins');
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000005');
select is(public.fn_family_join(nour_test.code('inv6')) ->> 'ok', 'true', 'Dawud joins');
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000006');
select is(public.fn_family_join(nour_test.code('inv7')) ->> 'ok', 'true', 'Elias joins (5/5)');
select is((public.fn_family_overview() #>> '{group,seats_used}')::int, 5, 'seats_used = 5');
reset role;

-- A stray pending invite (e.g. created before a seat filled) cannot overfill the group.
select nour_test.remember('inv_stray', jsonb_build_object('code', public.fn_family_generate_code())::text);
insert into public.family_invites (group_id, code, created_by)
values (nour_test.group_of('c0000000-0000-4000-8000-000000000001'), nour_test.code('inv_stray'),
        'c0000000-0000-4000-8000-000000000001');
-- Expired / inactive / full answers count as failed attempts (no free
-- oracle), so start Fatima from a clean window for this scenario.
delete from public.family_join_attempts where user_id = 'c0000000-0000-4000-8000-000000000007';
select nour_test.login('c0000000-0000-4000-8000-000000000007');                           -- Fatima
select is(public.fn_family_preview_invite(nour_test.code('inv_stray')) ->> 'error', 'family_full', 'preview of a full group → family_full');
select is(public.fn_family_join(nour_test.code('inv_stray')) ->> 'error', 'family_full', 'join a full group → family_full');
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000001');
select throws_ok('select public.fn_family_create_invite(true)', 'family_full', 'full group: no new invite');
reset role;

-- Defense in depth below the RPCs.
select throws_ok($$insert into public.family_members (group_id, user_id, role)
                   values (nour_test.group_of('c0000000-0000-4000-8000-000000000001'),
                           'c0000000-0000-4000-8000-000000000007', 'member')$$,
  'family_full', 'seat guard trigger refuses a 6th row');
select throws_ok($$insert into public.family_members (group_id, user_id, role)
                   values (nour_test.group_of('c0000000-0000-4000-8000-000000000011'),
                           'c0000000-0000-4000-8000-000000000003', 'member')$$,
  '23505', null, 'unique index: one group per user (F2)');
select ok(not has_table_privilege('authenticated', 'public.family_members', 'insert')
          and not has_table_privilege('authenticated', 'public.family_invites', 'update')
          and not has_table_privilege('authenticated', 'public.family_groups', 'delete'),
  'no client writes on family tables');

-- ===========================================================================
-- 8. Remove member
-- ===========================================================================
select nour_test.login('c0000000-0000-4000-8000-000000000003');                           -- Bilal (member)
select throws_ok($$select public.fn_family_remove_member('c0000000-0000-4000-8000-000000000004')$$,
  'not_family_owner', 'a member cannot remove members');
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000001');
select lives_ok($$select public.fn_family_remove_member('c0000000-0000-4000-8000-000000000006')$$, 'owner removes Elias');
select throws_ok($$select public.fn_family_remove_member('c0000000-0000-4000-8000-000000000002')$$,
  'not_family_member', 'removing a non-member → not_family_member');
select throws_ok($$select public.fn_family_remove_member('c0000000-0000-4000-8000-000000000001')$$,
  'not_family_member', 'the owner cannot remove themself');
select is(nour_test.premium('c0000000-0000-4000-8000-000000000006'), false, 'removed member loses premium immediately');
reset role;
select is((select count(*)::int from public.push_outbox
            where kind = 'family_removed' and user_ids = array['c0000000-0000-4000-8000-000000000006'::uuid]), 1,
  'outbox: family_removed → removed member');
select is((select count(*)::int from public.family_events
            where type = 'removed' and user_id = 'c0000000-0000-4000-8000-000000000006'), 1, 'event removed');
select is((select is_premium from public.user_entitlements where user_id = 'c0000000-0000-4000-8000-000000000006'),
  false, 'removed member cache refreshed');

-- ===========================================================================
-- 9. Churn limit (F12): 8 joins per group per rolling 365 days
-- ===========================================================================
-- So far: Alice, Bilal, Chafia, Dawud, Elias = 5 joins. Add 2 recent + 1 old.
update public.family_invites set status = 'revoked' where code = nour_test.code('inv_stray');
insert into public.family_events (group_id, user_id, actor_id, type, created_at)
values (nour_test.group_of('c0000000-0000-4000-8000-000000000001'), gen_random_uuid(), null, 'joined', now() - interval '100 days'),
       (nour_test.group_of('c0000000-0000-4000-8000-000000000001'), gen_random_uuid(), null, 'joined', now() - interval '200 days'),
       (nour_test.group_of('c0000000-0000-4000-8000-000000000001'), gen_random_uuid(), null, 'joined', now() - interval '400 days');
select nour_test.login('c0000000-0000-4000-8000-000000000001');
select nour_test.remember('inv8', public.fn_family_create_invite(true)::text);
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000007');                           -- Fatima: 8th join in 365 d
select is(public.fn_family_join(nour_test.code('inv8')) ->> 'ok', 'true', '8th join within 365 days is allowed (the 400-day-old one is ignored)');
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000001');
select lives_ok($$select public.fn_family_remove_member('c0000000-0000-4000-8000-000000000007')$$, 'owner removes Fatima');
select nour_test.remember('inv9', public.fn_family_create_invite(true)::text);
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000008');                           -- Ghali: 9th
select is(public.fn_family_join(nour_test.code('inv9')) ->> 'error', 'family_join_limit', '9th join within 365 days → family_join_limit');
reset role;
select is((select count(*)::int from public.family_members where user_id = 'c0000000-0000-4000-8000-000000000008'), 0,
  'churn-limited user did not join');
update public.app_config set value = '20'::jsonb where key = 'family_max_joins_per_year';
select nour_test.login('c0000000-0000-4000-8000-000000000008');
select is(public.fn_family_join(nour_test.code('inv9')) ->> 'ok', 'true', 'the limit is tunable in app_config.family_max_joins_per_year');
reset role;
update public.app_config set value = '8'::jsonb where key = 'family_max_joins_per_year';
select nour_test.login('c0000000-0000-4000-8000-000000000001');
select lives_ok($$select public.fn_family_remove_member('c0000000-0000-4000-8000-000000000008')$$, 'owner removes Ghali');
select throws_ok('select public.fn_family_create_invite(true)', 'too_many_invites',
  '10 invites created in 24 h → too_many_invites');
reset role;
update public.family_invites set created_at = now() - interval '25 hours'
 where group_id = nour_test.group_of('c0000000-0000-4000-8000-000000000001') and status <> 'pending';
select nour_test.login('c0000000-0000-4000-8000-000000000001');
select nour_test.remember('inv10', public.fn_family_create_invite(true)::text);
reset role;

-- ===========================================================================
-- 10. Owner expiry (F6): members lose premium, group kept; renew → back
-- ===========================================================================
-- Members now: Owner, Bilal, Chafia, Dawud.
select nour_test.give_family('c0000000-0000-4000-8000-000000000001', now() - interval '1 minute');
select is(nour_test.premium('c0000000-0000-4000-8000-000000000003'), false, 'owner expired → member Bilal not premium');
select is(nour_test.premium('c0000000-0000-4000-8000-000000000004'), false, 'owner expired → member Chafia not premium');
select is((select count(*)::int from public.user_entitlements
            where user_id in ('c0000000-0000-4000-8000-000000000003', 'c0000000-0000-4000-8000-000000000004',
                              'c0000000-0000-4000-8000-000000000005') and not is_premium), 3,
  'owner expired → members'' cache refreshed (fan-out)');
select is((select count(*)::int from public.push_outbox
            where kind = 'family_premium_ended'
              and user_ids @> array['c0000000-0000-4000-8000-000000000003', 'c0000000-0000-4000-8000-000000000004',
                                    'c0000000-0000-4000-8000-000000000005']::uuid[]
              and not user_ids @> array['c0000000-0000-4000-8000-000000000001'::uuid]), 1,
  'outbox: family_premium_ended → every member (not the owner)');
select is((select count(*)::int from public.family_members
            where group_id = nour_test.group_of('c0000000-0000-4000-8000-000000000001')), 4,
  'group and members are kept');

select nour_test.login('c0000000-0000-4000-8000-000000000008');
select is(public.fn_family_join(nour_test.code('inv10')) ->> 'error', 'family_inactive', 'join an inactive group → family_inactive');
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000001');
select throws_ok('select public.fn_family_create_invite(true)', 'family_inactive', 'inactive group: no new invite');
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000003');
select is(public.fn_family_overview() #>> '{group,is_active}', 'false', 'member overview shows the group inactive');
reset role;

select nour_test.give_family('c0000000-0000-4000-8000-000000000001', now() + interval '1 year');
select is(nour_test.premium('c0000000-0000-4000-8000-000000000003'), true, 'owner renews → member premium again, no action');
select is((select row(is_premium, source)::text from public.user_entitlements
            where user_id = 'c0000000-0000-4000-8000-000000000003'), '(t,family)', 'renewal refreshes the members'' cache');
select is((select count(*)::int from public.family_groups where owner_id = 'c0000000-0000-4000-8000-000000000001'), 1,
  'renewal reuses the same group');

-- Natural expiry: RevenueCat's EXPIRATION webhook always arrives AFTER the
-- expiry instant. The stored snapshot (synced a day ago) was active then; the
-- transition must still be detected and the members notified once.
update public.subscriptions
   set family_owner_expires_at = now() - interval '1 minute',
       premium_expires_at      = now() - interval '1 minute',
       last_synced_at          = now() - interval '1 day'
 where user_id = 'c0000000-0000-4000-8000-000000000001';
select is(nour_test.premium('c0000000-0000-4000-8000-000000000003'), false,
  'natural expiry: members are not premium as soon as the instant passes (read-time check)');
select nour_test.give_family('c0000000-0000-4000-8000-000000000001', now() - interval '1 minute');   -- late EXPIRATION webhook
select is((select count(*)::int from public.push_outbox where kind = 'family_premium_ended'), 2,
  'natural expiry: a late EXPIRATION webhook still sends family_premium_ended');
select nour_test.give_family('c0000000-0000-4000-8000-000000000001', now() - interval '1 minute');   -- duplicate / later sync
select is((select count(*)::int from public.push_outbox where kind = 'family_premium_ended'), 2,
  'natural expiry: a second inactive snapshot does not notify again');
select nour_test.give_family('c0000000-0000-4000-8000-000000000001', now() + interval '1 year');
select is(nour_test.premium('c0000000-0000-4000-8000-000000000003'), true, 'resubscribe after a lapse → members premium again');

-- ===========================================================================
-- 11. A member who buys Family becomes owner of a new group (server safety net)
-- ===========================================================================
select nour_test.give_family('c0000000-0000-4000-8000-000000000005', now() + interval '1 year');   -- Dawud
select is((select role from public.family_members where user_id = 'c0000000-0000-4000-8000-000000000005'), 'owner',
  'Dawud now owns his own group');
select is((select count(*)::int from public.family_members
            where group_id = nour_test.group_of('c0000000-0000-4000-8000-000000000001')), 3,
  'Dawud left the previous group');
select is((select count(*)::int from public.push_outbox
            where kind = 'family_member_left' and user_ids = array['c0000000-0000-4000-8000-000000000001'::uuid]
              and params ->> 'name' = 'Dawud'), 1, 'outbox: previous owner told that Dawud left');

-- ===========================================================================
-- 11b. Rename (owner only)
-- ===========================================================================
select nour_test.login('c0000000-0000-4000-8000-000000000001');
select lives_ok($$select public.fn_family_rename('  Les Benali  ')$$, 'owner renames the family');
select is(public.fn_family_overview() #>> '{group,name}', 'Les Benali', 'name is trimmed');
select throws_ok($$select public.fn_family_rename(repeat('x', 41))$$, 'invalid_name', 'names over 40 chars are refused');
select lives_ok($$select public.fn_family_rename('   ')$$, 'a blank name resets to the default');
select is(public.fn_family_overview() #> '{group,name}', 'null'::jsonb, 'blank name → null');
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000004');
select throws_ok($$select public.fn_family_rename('Hijack')$$, 'not_family_owner', 'a member cannot rename');
reset role;

-- ===========================================================================
-- 12. Dissolve
-- ===========================================================================
select nour_test.login('c0000000-0000-4000-8000-000000000004');
select throws_ok('select public.fn_family_dissolve()', 'not_family_owner', 'a member cannot dissolve');
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000001');
select lives_ok('select public.fn_family_dissolve()', 'owner dissolves');
select is(public.fn_family_overview() -> 'group', 'null'::jsonb, 'dissolved: owner overview → {group:null}');
select is(public.fn_current_user_is_premium(), true, 'the owner keeps their own premium');
reset role;
select is(nour_test.group_of('c0000000-0000-4000-8000-000000000001'), null::uuid, 'group deleted');
select is(nour_test.premium('c0000000-0000-4000-8000-000000000003'), false, 'dissolved → Bilal not premium');
select is(nour_test.premium('c0000000-0000-4000-8000-000000000004'), false, 'dissolved → Chafia not premium');
select is((select count(*)::int from public.user_entitlements
            where user_id in ('c0000000-0000-4000-8000-000000000003', 'c0000000-0000-4000-8000-000000000004')
              and not is_premium and family_group_id is null), 2, 'dissolved → members'' cache refreshed');
select is((select count(*)::int from public.push_outbox
            where kind = 'family_dissolved'
              and user_ids @> array['c0000000-0000-4000-8000-000000000003', 'c0000000-0000-4000-8000-000000000004']::uuid[]
              and cardinality(user_ids) = 2), 1, 'outbox: family_dissolved → the members');

-- Restart: the owner dissolved while Family is still active → a new invite recreates the group.
select nour_test.login('c0000000-0000-4000-8000-000000000001');
select lives_ok('select public.fn_family_create_invite()', 'owner without group (Family active) can invite again');
select is((public.fn_family_overview() #>> '{group,seats_used}')::int, 1, 'group recreated with the owner only');
reset role;
-- …but never for someone who is a member of another family.
select nour_test.login('c0000000-0000-4000-8000-000000000003');
select throws_ok('select public.fn_family_create_invite()', 'not_family_owner', 'free user without Family → not_family_owner');
reset role;

-- ===========================================================================
-- 13. Account deletion (R8.3)
-- ===========================================================================
-- Owner Three + Member Three
select nour_test.give_family('c0000000-0000-4000-8000-000000000021', now() + interval '1 year');
select nour_test.login('c0000000-0000-4000-8000-000000000021');
select nour_test.remember('inv_o3', public.fn_family_create_invite()::text);
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000022');
select is(public.fn_family_join(nour_test.code('inv_o3')) ->> 'ok', 'true', 'Member Three joins Owner Three');
reset role;
select nour_test.remember('group_o3', nour_test.group_of('c0000000-0000-4000-8000-000000000021')::text);

delete from auth.users where id = 'c0000000-0000-4000-8000-000000000021';
select is((select count(*)::int from public.family_groups where id = nour_test.recall('group_o3')::uuid), 0,
  'owner account deleted → group dissolved');
select is(nour_test.premium('c0000000-0000-4000-8000-000000000022'), false, 'owner account deleted → member not premium');
select is((select is_premium from public.user_entitlements where user_id = 'c0000000-0000-4000-8000-000000000022'),
  false, 'owner account deleted → member cache says not premium right away');
select is((select count(*)::int from public.push_outbox
            where kind = 'family_dissolved' and user_ids = array['c0000000-0000-4000-8000-000000000022'::uuid]
              and params ->> 'owner_name' = 'Owner Three'), 1, 'owner account deleted → members notified');

-- Owner Four + Member Four
select nour_test.give_family('c0000000-0000-4000-8000-000000000031', now() + interval '1 year');
select nour_test.login('c0000000-0000-4000-8000-000000000031');
select nour_test.remember('inv_o4', public.fn_family_create_invite()::text);
reset role;
select nour_test.login('c0000000-0000-4000-8000-000000000032');
select is(public.fn_family_join(nour_test.code('inv_o4')) ->> 'ok', 'true', 'Member Four joins Owner Four');
reset role;

delete from auth.users where id = 'c0000000-0000-4000-8000-000000000032';
select is((select count(*)::int from public.family_members
            where group_id = nour_test.group_of('c0000000-0000-4000-8000-000000000031')), 1,
  'member account deleted → membership gone, group kept');
select is((select count(*)::int from public.push_outbox
            where kind = 'family_member_left' and user_ids = array['c0000000-0000-4000-8000-000000000031'::uuid]
              and params ->> 'name' = 'Member Four'), 1, 'member account deleted → owner notified');
select is((select count(*)::int from public.family_invites
            where group_id = nour_test.group_of('c0000000-0000-4000-8000-000000000031') and accepted_by is null
              and status = 'accepted'), 1, 'accepted invite kept with accepted_by nulled');

select * from finish();
rollback;
