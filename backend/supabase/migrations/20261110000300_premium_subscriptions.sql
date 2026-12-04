-- =============================================================================
-- Premium P1 — subscriptions (RevenueCat → Supabase source of truth).
-- Why: docs/v2_premium/03_SUBSCRIPTIONS_REVENUECAT.md §3 + 02_SECURITY_RULES.md.
--
--   * RevenueCat validates receipts; Supabase decides access.
--   * Webhook = trigger, REST = state: edge functions fetch the customer from
--     RevenueCat and call fn_rc_apply_snapshot (service role only).
--   * ONE function decides Premium: public.fn_is_premium(uid). Every other
--     reader (the app RPC, the realtime cache, RLS helpers) derives from it.
--   * Time-based access is evaluated at read time (expires_at > now()); a cron
--     only fixes the cosmetic cache and can never extend access (R2.8).
--
-- The Family Pack migration (…_family_pack.sql) replaces fn_is_premium,
-- fn_entitlement_snapshot and fn_subscription_after_apply with `create or
-- replace` to add the family branch. Output shapes are final here.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 0. Feature flags (kill switches, default OFF until launch) + premium config.
-- -----------------------------------------------------------------------------
insert into public.app_config (key, value) values
  ('premium_enabled',             'false'::jsonb),
  ('family_enabled',              'false'::jsonb),
  ('onboarding_paywall_enabled',  'true'::jsonb),
  -- Decision O4: 3 free reciters — client to confirm. ReciterType.name values.
  ('free_reciters',               '["alafasy","husary","minshawi"]'::jsonb)
on conflict (key) do nothing;

-- -----------------------------------------------------------------------------
-- 1. revenuecat_events — webhook idempotency + audit. Service role only.
--    No FK on app_user_id on purpose: the audit survives account deletion.
-- -----------------------------------------------------------------------------
create table if not exists public.revenuecat_events (
  id            text primary key,              -- RevenueCat event.id
  type          text not null,
  app_user_id   text,
  environment   text,                          -- SANDBOX | PRODUCTION
  event_at      timestamptz,
  payload       jsonb not null,                -- event minus subscriber_attributes (PII)
  received_at   timestamptz not null default now(),
  processed_at  timestamptz,
  error         text
);
create index if not exists revenuecat_events_user_idx
  on public.revenuecat_events(app_user_id, received_at desc);
alter table public.revenuecat_events enable row level security;
revoke all on table public.revenuecat_events from anon, authenticated;

-- -----------------------------------------------------------------------------
-- 2. subscription_products — catalog for display/analytics only. Access is
--    decided by RevenueCat ENTITLEMENTS, never by product ids.
-- -----------------------------------------------------------------------------
create table if not exists public.subscription_products (
  store_product_id text primary key,
  plan             text not null check (plan in ('premium_monthly','premium_annual','family_annual','family_monthly')),
  is_family        boolean not null default false,
  created_at       timestamptz not null default now()
);
insert into public.subscription_products(store_product_id, plan, is_family) values
  ('nour_premium_monthly', 'premium_monthly', false), ('nour_premium:monthly', 'premium_monthly', false),
  ('nour_premium_annual',  'premium_annual',  false), ('nour_premium:annual',  'premium_annual',  false),
  ('nour_family_annual',   'family_annual',   true),  ('nour_family:annual',   'family_annual',   true),
  ('nour_family_monthly',  'family_monthly',  true),  ('nour_family:monthly',  'family_monthly',  true),
  -- fallbacks when the REST API reports the Play subscription id only
  ('nour_family',          'family_annual',   true),  ('nour_premium',         'premium_annual',  false)
on conflict (store_product_id) do nothing;

alter table public.subscription_products enable row level security;
drop policy if exists subscription_products_read on public.subscription_products;
create policy subscription_products_read on public.subscription_products
  for select to authenticated using (true);
drop policy if exists subscription_products_admin_write on public.subscription_products;
create policy subscription_products_admin_write on public.subscription_products
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- -----------------------------------------------------------------------------
-- 3. subscriptions — one snapshot row per user. Self-read only, no client
--    writes (R2.2). Written exclusively by fn_rc_apply_snapshot.
-- -----------------------------------------------------------------------------
create table if not exists public.subscriptions (
  user_id                    uuid primary key references public.profiles(id) on delete cascade,
  premium_expires_at         timestamptz,   -- end of 'premium' access incl. grace; 'infinity' if non-expiring
  family_owner_expires_at    timestamptz,   -- same for 'family_owner'
  product_id                 text,
  plan                       text,
  store                      text,
  environment                text not null default 'production' check (environment in ('production','sandbox')),
  period_type                text,          -- trial | intro | normal | promotional | prepaid
  will_renew                 boolean,
  billing_issue_detected_at  timestamptz,
  grace_period_expires_at    timestamptz,
  unsubscribe_detected_at    timestamptz,
  refunded_at                timestamptz,
  original_purchase_at       timestamptz,
  management_url             text,
  last_event_id              text,
  last_event_type            text,
  last_synced_at             timestamptz not null default now(),
  created_at                 timestamptz not null default now(),
  updated_at                 timestamptz not null default now()
);
drop trigger if exists trg_subscriptions_updated_at on public.subscriptions;
create trigger trg_subscriptions_updated_at
  before update on public.subscriptions
  for each row execute function public.set_updated_at();

alter table public.subscriptions enable row level security;
revoke insert, update, delete on table public.subscriptions from anon, authenticated;
drop policy if exists subscriptions_self_read on public.subscriptions;
create policy subscriptions_self_read on public.subscriptions
  for select to authenticated using (user_id = auth.uid() or public.is_admin());

-- -----------------------------------------------------------------------------
-- 4. user_entitlements — derived realtime cache for the app (self-read only).
--    NEVER read for server-side decisions: use fn_is_premium.
-- -----------------------------------------------------------------------------
create table if not exists public.user_entitlements (
  user_id          uuid primary key references public.profiles(id) on delete cascade,
  is_premium       boolean not null default false,
  source           text not null default 'none' check (source in ('none','own','family')),
  expires_at       timestamptz,
  plan             text,
  is_family_owner  boolean not null default false,
  family_group_id  uuid,
  will_renew       boolean,
  in_grace_period  boolean not null default false,
  billing_issue    boolean not null default false,
  is_trial         boolean not null default false,
  updated_at       timestamptz not null default now()
);
alter table public.user_entitlements enable row level security;
revoke insert, update, delete on table public.user_entitlements from anon, authenticated;
drop policy if exists user_entitlements_self_read on public.user_entitlements;
create policy user_entitlements_self_read on public.user_entitlements
  for select to authenticated using (user_id = auth.uid());

do $$ begin
  alter publication supabase_realtime add table public.user_entitlements;
exception
  when duplicate_object then null;
  when undefined_object then raise notice 'supabase_realtime publication missing';
end $$;

-- -----------------------------------------------------------------------------
-- 5. fn_is_premium — THE single truth (P1: own subscription only).
--    service_role only; SECURITY DEFINER callers run as owner.
-- -----------------------------------------------------------------------------
create or replace function public.fn_is_premium(p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.subscriptions s
     where s.user_id = p_user and s.premium_expires_at > now()
  );
$$;
revoke all on function public.fn_is_premium(uuid) from public, anon, authenticated;
grant execute on function public.fn_is_premium(uuid) to service_role;

-- RLS / RPC helper for Premium features: only ever reflects the caller.
create or replace function public.fn_current_user_is_premium()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select auth.uid() is not null and public.fn_is_premium(auth.uid());
$$;
revoke all on function public.fn_current_user_is_premium() from public, anon;
grant execute on function public.fn_current_user_is_premium() to authenticated, service_role;

-- -----------------------------------------------------------------------------
-- 6. fn_entitlement_snapshot — full computed status for ONE user (internal).
--    is_premium is always fn_is_premium(p_user), so the two never disagree.
-- -----------------------------------------------------------------------------
create or replace function public.fn_entitlement_snapshot(p_user uuid)
returns table (
  is_premium        boolean,
  source            text,
  expires_at        timestamptz,
  plan              text,
  is_family_owner   boolean,
  family_group_id   uuid,
  family_owner_name text,
  will_renew        boolean,
  in_grace_period   boolean,
  billing_issue     boolean,
  is_trial          boolean,
  management_url    text
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  s        public.subscriptions%rowtype;
  v_own    boolean;
  v_prem   boolean := public.fn_is_premium(p_user);
begin
  select * into s from public.subscriptions where user_id = p_user;
  v_own := coalesce(s.premium_expires_at > now(), false);

  return query select
    v_prem,
    case when v_own then 'own' else 'none' end,
    case when v_own then s.premium_expires_at end,
    case when v_own then s.plan end,
    coalesce(s.family_owner_expires_at > now(), false),
    null::uuid,
    null::text,
    case when v_own then s.will_renew end,
    v_own and coalesce(s.grace_period_expires_at > now(), false),
    v_own and s.billing_issue_detected_at is not null,
    v_own and coalesce(s.period_type = 'trial', false),
    s.management_url;
end;
$$;
revoke all on function public.fn_entitlement_snapshot(uuid) from public, anon, authenticated;
grant execute on function public.fn_entitlement_snapshot(uuid) to service_role;

-- -----------------------------------------------------------------------------
-- 7. fn_refresh_entitlements — recompute the realtime cache (internal).
-- -----------------------------------------------------------------------------
create or replace function public.fn_refresh_entitlements(p_users uuid[])
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid;
begin
  for v_user in
    select distinct u from unnest(coalesce(p_users, '{}'::uuid[])) u
     where u is not null and exists (select 1 from public.profiles p where p.id = u)
  loop
    insert into public.user_entitlements as e (
      user_id, is_premium, source, expires_at, plan, is_family_owner, family_group_id,
      will_renew, in_grace_period, billing_issue, is_trial, updated_at)
    select v_user, x.is_premium, x.source, x.expires_at, x.plan, x.is_family_owner, x.family_group_id,
           x.will_renew, x.in_grace_period, x.billing_issue, x.is_trial, now()
      from public.fn_entitlement_snapshot(v_user) x
    on conflict (user_id) do update set
      is_premium      = excluded.is_premium,
      source          = excluded.source,
      expires_at      = excluded.expires_at,
      plan            = excluded.plan,
      is_family_owner = excluded.is_family_owner,
      family_group_id = excluded.family_group_id,
      will_renew      = excluded.will_renew,
      in_grace_period = excluded.in_grace_period,
      billing_issue   = excluded.billing_issue,
      is_trial        = excluded.is_trial,
      updated_at      = now();
  end loop;
end;
$$;
revoke all on function public.fn_refresh_entitlements(uuid[]) from public, anon, authenticated;
grant execute on function public.fn_refresh_entitlements(uuid[]) to service_role;

-- -----------------------------------------------------------------------------
-- 8. fn_my_premium_status — live computation for the app (caller only).
-- -----------------------------------------------------------------------------
create or replace function public.fn_my_premium_status()
returns table (
  is_premium        boolean,
  source            text,
  expires_at        timestamptz,
  plan              text,
  is_family_owner   boolean,
  family_group_id   uuid,
  family_owner_name text,
  will_renew        boolean,
  in_grace_period   boolean,
  billing_issue     boolean,
  is_trial          boolean,
  management_url    text,
  synced_at         timestamptz,
  server_now        timestamptz
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  return query
    select x.*, (select s.last_synced_at from public.subscriptions s where s.user_id = v_user), now()
      from public.fn_entitlement_snapshot(v_user) x;
end;
$$;
revoke all on function public.fn_my_premium_status() from public, anon;
grant execute on function public.fn_my_premium_status() to authenticated;

-- -----------------------------------------------------------------------------
-- 9. Transition hook (P1: no-op). The Family Pack migration replaces it to
--    create/close family groups and enqueue pushes inside the same transaction.
-- -----------------------------------------------------------------------------
create or replace function public.fn_subscription_after_apply(
  p_user              uuid,
  p_old_family_active boolean,
  p_new_family_active boolean,
  p_billing_issue_new boolean
) returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  return;
end;
$$;
revoke all on function public.fn_subscription_after_apply(uuid, boolean, boolean, boolean) from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- 10. fn_rc_apply_snapshot — the ONLY writer of `subscriptions` (service role).
--     p_snap is the normalized output of _shared/revenuecat.ts normalize():
--       premium_expires_at, family_owner_expires_at, product_id, store,
--       environment, period_type, will_renew, billing_issue_detected_at,
--       grace_period_expires_at, unsubscribe_detected_at, refunded_at,
--       original_purchase_at, management_url
--     Timestamps are ISO strings, 'infinity' or null.
-- -----------------------------------------------------------------------------
create or replace function public.fn_rc_apply_snapshot(
  p_user       uuid,
  p_snap       jsonb,
  p_event_id   text,
  p_event_type text
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old          public.subscriptions%rowtype;
  v_had_row      boolean;
  v_product      text := nullif(p_snap->>'product_id', '');
  v_plan         text;
  v_env          text := case when lower(coalesce(p_snap->>'environment','')) = 'sandbox'
                               then 'sandbox' else 'production' end;
  v_family_exp   timestamptz := (p_snap->>'family_owner_expires_at')::timestamptz;
  v_billing      timestamptz := (p_snap->>'billing_issue_detected_at')::timestamptz;
  v_old_family   boolean;
  v_new_family   boolean;
begin
  if p_user is null or not exists (select 1 from public.profiles where id = p_user) then
    raise exception 'unknown_user';
  end if;

  select * into v_old from public.subscriptions where user_id = p_user for update;
  v_had_row := found;

  if v_product is not null then
    select sp.plan into v_plan from public.subscription_products sp where sp.store_product_id = v_product;
    if v_plan is null then
      -- Play reports "subscriptionId:basePlanId"; try the subscription id alone.
      select sp.plan into v_plan from public.subscription_products sp
       where sp.store_product_id = split_part(v_product, ':', 1);
    end if;
    if v_plan is null then
      raise warning 'fn_rc_apply_snapshot: unknown product %', v_product;
    end if;
  end if;

  insert into public.subscriptions as s (
    user_id, premium_expires_at, family_owner_expires_at, product_id, plan, store, environment,
    period_type, will_renew, billing_issue_detected_at, grace_period_expires_at,
    unsubscribe_detected_at, refunded_at, original_purchase_at, management_url,
    last_event_id, last_event_type, last_synced_at)
  values (
    p_user,
    (p_snap->>'premium_expires_at')::timestamptz,
    v_family_exp,
    v_product,
    v_plan,
    nullif(p_snap->>'store', ''),
    v_env,
    nullif(p_snap->>'period_type', ''),
    (p_snap->>'will_renew')::boolean,
    v_billing,
    (p_snap->>'grace_period_expires_at')::timestamptz,
    (p_snap->>'unsubscribe_detected_at')::timestamptz,
    (p_snap->>'refunded_at')::timestamptz,
    (p_snap->>'original_purchase_at')::timestamptz,
    nullif(p_snap->>'management_url', ''),
    p_event_id,
    p_event_type,
    now())
  on conflict (user_id) do update set
    premium_expires_at        = excluded.premium_expires_at,
    family_owner_expires_at   = excluded.family_owner_expires_at,
    product_id                = excluded.product_id,
    plan                      = excluded.plan,
    store                     = excluded.store,
    environment               = excluded.environment,
    period_type               = excluded.period_type,
    will_renew                = excluded.will_renew,
    billing_issue_detected_at = excluded.billing_issue_detected_at,
    grace_period_expires_at   = excluded.grace_period_expires_at,
    unsubscribe_detected_at   = excluded.unsubscribe_detected_at,
    refunded_at               = excluded.refunded_at,
    original_purchase_at      = excluded.original_purchase_at,
    management_url            = excluded.management_url,
    last_event_id             = coalesce(excluded.last_event_id, s.last_event_id),
    last_event_type           = excluded.last_event_type,
    last_synced_at            = now();

  if v_had_row and v_old.refunded_at is null and (p_snap->>'refunded_at') is not null then
    raise log 'fn_rc_apply_snapshot: refund detected for %', left(p_user::text, 8);
  end if;

  -- "Was active" = active as of the previously applied snapshot, not as of
  -- now(): an EXPIRATION webhook always arrives after the expiry instant, so
  -- comparing with now() would never see the active → inactive transition.
  v_old_family := v_had_row and coalesce(v_old.family_owner_expires_at > v_old.last_synced_at, false);
  v_new_family := coalesce(v_family_exp > now(), false);

  perform public.fn_subscription_after_apply(
    p_user,
    v_old_family,
    v_new_family,
    v_billing is not null and (not v_had_row or v_old.billing_issue_detected_at is null)
  );

  perform public.fn_refresh_entitlements(array[p_user]);
end;
$$;
revoke all on function public.fn_rc_apply_snapshot(uuid, jsonb, text, text) from public, anon, authenticated;
grant execute on function public.fn_rc_apply_snapshot(uuid, jsonb, text, text) to service_role;

-- -----------------------------------------------------------------------------
-- 11. Cosmetic cache fix (cron */15). Never extends access: it only recomputes
--     rows whose cached expiry has passed.
-- -----------------------------------------------------------------------------
create or replace function public.fn_refresh_expired_entitlements()
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  v_users uuid[];
begin
  select coalesce(array_agg(user_id), '{}') into v_users
    from public.user_entitlements
   where is_premium and expires_at is not null and expires_at < now();
  perform public.fn_refresh_entitlements(v_users);
  return cardinality(v_users);
end;
$$;
revoke all on function public.fn_refresh_expired_entitlements() from public, anon, authenticated;
grant execute on function public.fn_refresh_expired_entitlements() to service_role;

-- -----------------------------------------------------------------------------
-- 12. Support lookup (admin only): snapshot + last 20 events, no payload.
-- -----------------------------------------------------------------------------
create or replace function public.fn_admin_subscription_lookup(p_user uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not public.is_admin() then raise exception 'forbidden' using errcode = '42501'; end if;
  return jsonb_build_object(
    'subscription', (select to_jsonb(s) from public.subscriptions s where s.user_id = p_user),
    'entitlement',  (select to_jsonb(e) from public.user_entitlements e where e.user_id = p_user),
    'events', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', ev.id, 'type', ev.type, 'environment', ev.environment,
               'event_at', ev.event_at, 'received_at', ev.received_at,
               'processed_at', ev.processed_at, 'error', ev.error)
             order by ev.received_at desc)
        from (select * from public.revenuecat_events
               where app_user_id = p_user::text
               order by received_at desc limit 20) ev), '[]'::jsonb)
  );
end;
$$;
revoke all on function public.fn_admin_subscription_lookup(uuid) from public, anon;
grant execute on function public.fn_admin_subscription_lookup(uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- 13. Scheduling (guarded, like payments-expire-pending).
-- -----------------------------------------------------------------------------
do $$
begin
  begin
    create extension if not exists pg_cron;
  exception when others then
    raise notice 'pg_cron not available (%): schedule entitlement jobs manually.', sqlerrm;
  end;

  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'premium-refresh-expired';
    perform cron.schedule('premium-refresh-expired', '*/15 * * * *',
                          'select public.fn_refresh_expired_entitlements()');

    perform cron.unschedule(jobid) from cron.job where jobname = 'revenuecat-events-retention';
    perform cron.schedule('revenuecat-events-retention', '23 4 * * *',
      $job$delete from public.revenuecat_events where received_at < now() - interval '400 days'$job$);
  end if;
end $$;
