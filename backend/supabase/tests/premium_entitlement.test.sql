-- =============================================================================
-- Premium entitlement (03_SUBSCRIPTIONS_REVENUECAT.md, 02 R2.x, 07 §2.1)
-- Migrations under test: 20261110000300_premium_subscriptions.sql,
--                        20261110000400_premium_onboarding_paywall.sql
--
--   * fn_is_premium false/true around premium_expires_at; grace honoured
--   * fn_current_user_is_premium() only reflects the caller
--   * authenticated can't execute fn_is_premium / fn_rc_apply_snapshot
--   * authenticated can't insert/update subscriptions / user_entitlements
--   * onboarding_paywall_shown_at can only be set by the server RPC
--
-- Run: supabase test db
-- =============================================================================
begin;
create extension if not exists pgtap with schema extensions;
select plan(47);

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

-- Call only after `reset role`.
create or replace function nour_test.as_service()
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  perform set_config('role', 'service_role', true);
end $$;

-- Normalized RevenueCat snapshot (shape of _shared/revenuecat.ts normalize()).
create or replace function nour_test.snap(p_premium_exp timestamptz, p_family_exp timestamptz default null,
                                          p_extra jsonb default '{}'::jsonb)
returns jsonb language sql as $$
  select jsonb_build_object(
    'premium_expires_at', p_premium_exp,
    'family_owner_expires_at', p_family_exp,
    'product_id', 'nour_premium_monthly',
    'store', 'app_store',
    'environment', 'SANDBOX',
    'period_type', 'normal',
    'will_renew', true) || p_extra;
$$;

-- P = premium, F = free (expired sub), Q = paywall user
select nour_test.new_user('b0000000-0000-4000-8000-000000000001', 'Premium');
select nour_test.new_user('b0000000-0000-4000-8000-000000000002', 'Free');
select nour_test.new_user('b0000000-0000-4000-8000-000000000003', 'Paywall');

-- ---------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------
select ok(not has_function_privilege('authenticated', 'public.fn_is_premium(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.fn_is_premium(uuid)', 'execute'),
  'fn_is_premium is not executable by anon/authenticated');
select ok(has_function_privilege('service_role', 'public.fn_is_premium(uuid)', 'execute'),
  'fn_is_premium is executable by service_role');
select ok(not has_function_privilege('authenticated', 'public.fn_rc_apply_snapshot(uuid,jsonb,text,text)', 'execute')
          and not has_function_privilege('anon', 'public.fn_rc_apply_snapshot(uuid,jsonb,text,text)', 'execute')
          and has_function_privilege('service_role', 'public.fn_rc_apply_snapshot(uuid,jsonb,text,text)', 'execute'),
  'fn_rc_apply_snapshot is service_role only');
select ok(not has_function_privilege('authenticated', 'public.fn_refresh_entitlements(uuid[])', 'execute')
          and not has_function_privilege('authenticated', 'public.fn_entitlement_snapshot(uuid)', 'execute'),
  'fn_refresh_entitlements / fn_entitlement_snapshot are internal');
select ok(not has_table_privilege('authenticated', 'public.subscriptions', 'insert')
          and not has_table_privilege('authenticated', 'public.subscriptions', 'update')
          and not has_table_privilege('authenticated', 'public.subscriptions', 'delete')
          and not has_table_privilege('authenticated', 'public.user_entitlements', 'insert')
          and not has_table_privilege('authenticated', 'public.user_entitlements', 'update')
          and not has_table_privilege('authenticated', 'public.user_entitlements', 'delete'),
  'authenticated has no write privilege on subscriptions / user_entitlements');

-- ---------------------------------------------------------------------------
-- Writes through fn_rc_apply_snapshot (service role)
-- ---------------------------------------------------------------------------
select nour_test.as_service();
select lives_ok($$select public.fn_rc_apply_snapshot('b0000000-0000-4000-8000-000000000001',
                    nour_test.snap(now() + interval '30 days'), 'evt_p1', 'INITIAL_PURCHASE')$$,
  'service_role can apply a snapshot');
select lives_ok($$select public.fn_rc_apply_snapshot('b0000000-0000-4000-8000-000000000002',
                    nour_test.snap(now() - interval '1 day'), 'evt_f1', 'EXPIRATION')$$,
  'service_role can apply an expired snapshot');
select is(public.fn_is_premium('b0000000-0000-4000-8000-000000000001'), true, 'fn_is_premium: active subscription → true');
select is(public.fn_is_premium('b0000000-0000-4000-8000-000000000002'), false, 'fn_is_premium: expired subscription → false');
select is(public.fn_is_premium('b0000000-0000-4000-8000-000000000003'), false, 'fn_is_premium: no subscription → false');
select throws_ok($$select public.fn_rc_apply_snapshot('b0000000-0000-4000-8000-0000000000ff',
                    nour_test.snap(now() + interval '1 day'), 'evt_x', 'TEST')$$,
  'unknown_user', 'fn_rc_apply_snapshot refuses unknown users');
reset role;

select is((select plan from public.subscriptions where user_id = 'b0000000-0000-4000-8000-000000000001'),
  'premium_monthly', 'plan is mapped from the product catalog');
select is((select environment from public.subscriptions where user_id = 'b0000000-0000-4000-8000-000000000001'),
  'sandbox', 'environment is normalized');
select is((select row(is_premium, source)::text from public.user_entitlements
            where user_id = 'b0000000-0000-4000-8000-000000000001'),
  '(t,own)', 'user_entitlements cache: premium, source own');
select is((select row(is_premium, source)::text from public.user_entitlements
            where user_id = 'b0000000-0000-4000-8000-000000000002'),
  '(f,none)', 'user_entitlements cache: free, source none');

-- Boundaries around premium_expires_at (now() is constant in the transaction).
select public.fn_rc_apply_snapshot('b0000000-0000-4000-8000-000000000001', nour_test.snap(now()), 'evt_p2', 'RENEWAL');
select is(public.fn_is_premium('b0000000-0000-4000-8000-000000000001'), false, 'premium_expires_at = now() → not premium');
select public.fn_rc_apply_snapshot('b0000000-0000-4000-8000-000000000001', nour_test.snap(now() - interval '1 second'), 'evt_p3', 'EXPIRATION');
select is(public.fn_is_premium('b0000000-0000-4000-8000-000000000001'), false, 'premium_expires_at = now() - 1s → not premium');
select is((select is_premium from public.user_entitlements where user_id = 'b0000000-0000-4000-8000-000000000001'),
  false, 'expiry is reflected in the cache');
select public.fn_rc_apply_snapshot('b0000000-0000-4000-8000-000000000001', nour_test.snap(now() + interval '1 second'), 'evt_p4', 'RENEWAL');
select is(public.fn_is_premium('b0000000-0000-4000-8000-000000000001'), true, 'premium_expires_at = now() + 1s → premium');
select public.fn_rc_apply_snapshot('b0000000-0000-4000-8000-000000000001', nour_test.snap('infinity'::timestamptz), 'evt_p5', 'NON_RENEWING_PURCHASE');
select is(public.fn_is_premium('b0000000-0000-4000-8000-000000000001'), true, 'premium_expires_at = infinity → premium');

-- Grace period: premium_expires_at already includes the grace period.
select public.fn_rc_apply_snapshot('b0000000-0000-4000-8000-000000000001',
  nour_test.snap(now() + interval '3 days', null, jsonb_build_object(
    'grace_period_expires_at', now() + interval '3 days',
    'billing_issue_detected_at', now() - interval '1 day')), 'evt_p6', 'BILLING_ISSUE');
select is(public.fn_is_premium('b0000000-0000-4000-8000-000000000001'), true, 'grace period → still premium');
select is((select row(is_premium, in_grace_period, billing_issue)::text from public.user_entitlements
            where user_id = 'b0000000-0000-4000-8000-000000000001'),
  '(t,t,t)', 'cache: premium, in grace, billing issue');
select public.fn_rc_apply_snapshot('b0000000-0000-4000-8000-000000000001',
  nour_test.snap(now() - interval '1 minute', null, jsonb_build_object(
    'grace_period_expires_at', now() - interval '1 minute',
    'billing_issue_detected_at', now() - interval '17 days')), 'evt_p7', 'EXPIRATION');
select is(public.fn_is_premium('b0000000-0000-4000-8000-000000000001'), false, 'grace period over → not premium');
select is((select row(is_premium, in_grace_period)::text from public.user_entitlements
            where user_id = 'b0000000-0000-4000-8000-000000000001'),
  '(f,f)', 'cache: not premium, not in grace');

-- Unknown product: applied (access is decided by entitlements), plan unknown.
select public.fn_rc_apply_snapshot('b0000000-0000-4000-8000-000000000001',
  nour_test.snap(now() + interval '30 days', null, '{"product_id":"some_future_product"}'), 'evt_p8', 'PRODUCT_CHANGE');
select is((select row(plan is null, premium_expires_at > now())::text from public.subscriptions
            where user_id = 'b0000000-0000-4000-8000-000000000001'),
  '(t,t)', 'unknown product: plan null, access from the snapshot');
-- Play "subscriptionId:basePlanId" fallback.
select public.fn_rc_apply_snapshot('b0000000-0000-4000-8000-000000000001',
  nour_test.snap(now() + interval '30 days', null, '{"product_id":"nour_premium:weird-base-plan","store":"play_store"}'), 'evt_p9', 'RENEWAL');
select is((select plan from public.subscriptions where user_id = 'b0000000-0000-4000-8000-000000000001'),
  'premium_annual', 'Play product id falls back to the subscription id');

-- Cosmetic cache cron never extends access; it only fixes stale rows.
update public.subscriptions set premium_expires_at = now() - interval '1 minute'
 where user_id = 'b0000000-0000-4000-8000-000000000002';
update public.user_entitlements set is_premium = true, expires_at = now() - interval '1 minute'
 where user_id = 'b0000000-0000-4000-8000-000000000002';
select ok(public.fn_refresh_expired_entitlements() >= 1, 'fn_refresh_expired_entitlements picks stale rows');
select is((select is_premium from public.user_entitlements where user_id = 'b0000000-0000-4000-8000-000000000002'),
  false, 'stale cached premium is corrected to false');

-- ---------------------------------------------------------------------------
-- Caller-only helpers and RLS
-- ---------------------------------------------------------------------------
select nour_test.login('b0000000-0000-4000-8000-000000000001');
select is(public.fn_current_user_is_premium(), true, 'fn_current_user_is_premium() as the premium user → true');
select is((select count(*)::int from public.subscriptions), 1, 'a user only sees their own subscription row');
select is((select count(*)::int from public.user_entitlements), 1, 'a user only sees their own entitlement row');
select is((select is_premium from public.fn_my_premium_status()), true, 'fn_my_premium_status() reflects the caller');
select throws_ok($$select public.fn_is_premium('b0000000-0000-4000-8000-000000000002')$$, '42501', null,
  'authenticated cannot execute fn_is_premium(uuid)');
select throws_ok($$select public.fn_rc_apply_snapshot('b0000000-0000-4000-8000-000000000002',
                    '{"premium_expires_at":"infinity"}'::jsonb, 'evt_hack', 'HACK')$$, '42501', null,
  'authenticated cannot execute fn_rc_apply_snapshot');
select throws_ok($$insert into public.subscriptions (user_id, premium_expires_at)
                   values ('b0000000-0000-4000-8000-000000000002', 'infinity')$$, '42501', null,
  'authenticated cannot insert into subscriptions');
select throws_ok($$update public.subscriptions set premium_expires_at = 'infinity'
                    where user_id = 'b0000000-0000-4000-8000-000000000001'$$, '42501', null,
  'authenticated cannot update their own subscription');
select throws_ok($$insert into public.user_entitlements (user_id, is_premium)
                   values ('b0000000-0000-4000-8000-000000000003', true)$$, '42501', null,
  'authenticated cannot insert into user_entitlements');
select throws_ok($$update public.user_entitlements set is_premium = true
                    where user_id = 'b0000000-0000-4000-8000-000000000001'$$, '42501', null,
  'authenticated cannot update user_entitlements');

reset role;
select nour_test.login('b0000000-0000-4000-8000-000000000002');
select is(public.fn_current_user_is_premium(), false, 'fn_current_user_is_premium() as the free user → false');
select is((select is_premium from public.fn_my_premium_status()), false, 'fn_my_premium_status() as the free user → false');
reset role;

-- ---------------------------------------------------------------------------
-- Onboarding paywall: once in a lifetime, server-set only
-- ---------------------------------------------------------------------------
select nour_test.login('b0000000-0000-4000-8000-000000000003');
select throws_ok($$update public.profiles set onboarding_paywall_shown_at = now()
                    where id = 'b0000000-0000-4000-8000-000000000003'$$, '42501', 'forbidden_column',
  'a client cannot set onboarding_paywall_shown_at directly');
select lives_ok($$update public.profiles set name = 'Renamed' where id = 'b0000000-0000-4000-8000-000000000003'$$,
  'other profile columns stay client-editable');
select isnt(public.fn_mark_onboarding_paywall_shown(), null::timestamptz, 'fn_mark_onboarding_paywall_shown() sets the column');
select throws_ok($$update public.profiles set onboarding_paywall_shown_at = null
                    where id = 'b0000000-0000-4000-8000-000000000003'$$, '42501', 'forbidden_column',
  'a client cannot reset onboarding_paywall_shown_at');
reset role;

-- A second call never moves the first timestamp.
select set_config('nour.trusted', 'on', true);
update public.profiles set onboarding_paywall_shown_at = '2026-01-01T00:00:00Z'
 where id = 'b0000000-0000-4000-8000-000000000003';
select set_config('nour.trusted', 'off', true);
select nour_test.login('b0000000-0000-4000-8000-000000000003');
select is(public.fn_mark_onboarding_paywall_shown(), '2026-01-01T00:00:00Z'::timestamptz,
  'fn_mark_onboarding_paywall_shown() is idempotent (keeps the first value)');
reset role;

-- New rows start empty whatever the client sends (non-trusted insert).
insert into auth.users (id, email) values ('b0000000-0000-4000-8000-000000000004', 'b4@test.nour.local');
delete from public.profiles where id = 'b0000000-0000-4000-8000-000000000004';
select nour_test.login('b0000000-0000-4000-8000-000000000004');   -- non-trusted claims
reset role;                                                         -- keep the claims, regain insert rights
insert into public.profiles (id, onboarding_paywall_shown_at)
values ('b0000000-0000-4000-8000-000000000004', now());
select is((select onboarding_paywall_shown_at from public.profiles where id = 'b0000000-0000-4000-8000-000000000004'),
  null::timestamptz, 'a non-trusted insert cannot pre-set onboarding_paywall_shown_at');
select ok(not has_function_privilege('anon', 'public.fn_mark_onboarding_paywall_shown()', 'execute'),
  'anon cannot execute fn_mark_onboarding_paywall_shown');

select * from finish();
rollback;
