-- =============================================================================
-- Family Pack (P6) — groups, members, invitations, entitlement branch,
-- membership RPCs, progress overview, top-5 leaderboard, goal tables.
-- Why: docs/v2_premium/05_FAMILY_PACK.md + 02_SECURITY_RULES.md §2, §5.
--
-- Security model
--   * RLS on every table, NO client policies (admin read only). Everything
--     goes through SECURITY DEFINER RPCs returning whitelisted columns (R5.1).
--   * Membership is checked at call time (R5.3); no cross-family data (R5.4).
--   * Seats / one-group-per-user: unique indexes + row locks + a constraint
--     trigger (R2.6). Concurrent joins serialize on the family_groups row.
--   * fn_family_join / fn_family_preview_invite never RAISE for expected
--     business failures: they return {ok:false,error} so the failed-attempt
--     row used for rate limiting is committed (§5.4).
-- =============================================================================

-- =============================================================================
-- 1. Tables
-- =============================================================================
create table if not exists public.family_groups (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null unique references public.profiles(id) on delete cascade,
  name        text check (name is null or char_length(btrim(name)) between 1 and 40),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
drop trigger if exists trg_family_groups_updated_at on public.family_groups;
create trigger trg_family_groups_updated_at
  before update on public.family_groups
  for each row execute function public.set_updated_at();

-- Owner is also a row (role = 'owner').
create table if not exists public.family_members (
  group_id   uuid not null references public.family_groups(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  role       text not null check (role in ('owner','member')),
  joined_at  timestamptz not null default now(),
  primary key (group_id, user_id)
);
create unique index if not exists family_members_one_group_per_user on public.family_members(user_id);          -- F2
create unique index if not exists family_members_one_owner_per_group on public.family_members(group_id) where role = 'owner';

-- Defense in depth for F1 (5 people max).
create or replace function public.fn_family_members_seat_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if (select count(*) from public.family_members where group_id = new.group_id) > 5 then
    raise exception 'family_full';
  end if;
  return null;
end;
$$;
revoke all on function public.fn_family_members_seat_guard() from public, anon, authenticated;
drop trigger if exists trg_family_members_seat_guard on public.family_members;
create constraint trigger trg_family_members_seat_guard
  after insert on public.family_members deferrable initially immediate
  for each row execute function public.fn_family_members_seat_guard();

create table if not exists public.family_invites (
  id           uuid primary key default gen_random_uuid(),
  group_id     uuid not null references public.family_groups(id) on delete cascade,
  code         text not null check (code ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$'),
  created_by   uuid not null references public.profiles(id) on delete cascade,
  created_at   timestamptz not null default now(),
  expires_at   timestamptz not null default now() + interval '48 hours',
  status       text not null default 'pending' check (status in ('pending','accepted','revoked','expired')),
  accepted_by  uuid references public.profiles(id) on delete set null,
  accepted_at  timestamptz
);
create unique index if not exists family_invites_pending_code on public.family_invites(code) where status = 'pending';
create index if not exists family_invites_code_idx on public.family_invites(code, created_at desc);
create index if not exists family_invites_group_idx on public.family_invites(group_id, status);

-- Audit + churn limit (F12). user_id has no FK: survives account deletion.
create table if not exists public.family_events (
  id         bigserial primary key,
  group_id   uuid not null references public.family_groups(id) on delete cascade,
  user_id    uuid,
  actor_id   uuid,
  type       text not null check (type in ('created','joined','left','removed','dissolved',
                                           'invite_created','invite_revoked','renamed')),
  created_at timestamptz not null default now()
);
create index if not exists family_events_group_type_idx on public.family_events(group_id, type, created_at desc);

-- Join / preview attempts for rate limiting (service role only).
create table if not exists public.family_join_attempts (
  id           bigserial primary key,
  user_id      uuid not null references public.profiles(id) on delete cascade,
  attempted_at timestamptz not null default now(),
  success      boolean not null
);
create index if not exists family_join_attempts_user_idx on public.family_join_attempts(user_id, attempted_at desc);

-- Goal tables (engine + RPCs in …_family_goals.sql).
create table if not exists public.family_goal_templates (
  kind                text primary key,
  target_per_member   int not null check (target_per_member > 0),
  duration_days       int check (duration_days is null or duration_days > 0),   -- null = Ramadan window
  is_enabled          boolean not null default true,
  sort_order          int not null default 0
);

create table if not exists public.family_goals (
  id           uuid primary key default gen_random_uuid(),
  group_id     uuid not null references public.family_groups(id) on delete cascade,
  kind         text not null references public.family_goal_templates(kind),
  target       int not null check (target > 0),
  progress     int not null default 0 check (progress >= 0),
  starts_at    timestamptz not null default now(),
  ends_at      timestamptz not null,
  status       text not null default 'active' check (status in ('active','completed','expired','cancelled')),
  created_by   uuid references public.profiles(id) on delete set null,
  created_at   timestamptz not null default now(),
  completed_at timestamptz
);
create index if not exists family_goals_active_idx on public.family_goals(group_id, kind) where status = 'active';
create index if not exists family_goals_group_idx on public.family_goals(group_id, created_at desc);

create table if not exists public.family_goal_milestones (
  goal_id     uuid not null references public.family_goals(id) on delete cascade,
  pct         smallint not null check (pct in (25,50,75,100)),
  reached_at  timestamptz not null default now(),
  primary key (goal_id, pct)
);

create table if not exists public.family_goal_contributions (
  goal_id   uuid not null references public.family_goals(id) on delete cascade,
  user_id   uuid not null references public.profiles(id) on delete cascade,
  day       date not null,
  amount    int not null default 0,
  primary key (goal_id, user_id, day)
);

-- RLS: on everywhere, admin read only, no client writes.
do $$
declare t text;
begin
  foreach t in array array['family_groups','family_members','family_invites','family_events',
                           'family_join_attempts','family_goals','family_goal_milestones',
                           'family_goal_contributions']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from anon, authenticated', t);
    execute format('drop policy if exists %I on public.%I', t || '_admin_read', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_admin())',
                   t || '_admin_read', t);
  end loop;
end $$;
-- the admin read policies need the SELECT privilege back for authenticated
grant select on public.family_groups, public.family_members, public.family_invites, public.family_events,
                public.family_join_attempts, public.family_goals, public.family_goal_milestones,
                public.family_goal_contributions to authenticated;

alter table public.family_goal_templates enable row level security;
drop policy if exists family_goal_templates_read on public.family_goal_templates;
create policy family_goal_templates_read on public.family_goal_templates
  for select to authenticated using (true);
drop policy if exists family_goal_templates_admin_write on public.family_goal_templates;
create policy family_goal_templates_admin_write on public.family_goal_templates
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

insert into public.app_config (key, value) values
  ('family_max_joins_per_year', '8'::jsonb)
on conflict (key) do nothing;

-- =============================================================================
-- 2. Internal helpers (never client-callable)
-- =============================================================================

-- Uppercase + keep [A-Z0-9] only ("k7q-2mx" → "K7Q2MX").
create or replace function public.fn_family_normalize_code(p_code text)
returns text
language sql
immutable
set search_path = public
as $$
  select regexp_replace(upper(coalesce(p_code, '')), '[^A-Z0-9]', '', 'g');
$$;
revoke all on function public.fn_family_normalize_code(text) from public, anon, authenticated;

create or replace function public.fn_family_code_is_valid(p_code text)
returns boolean
language sql
immutable
set search_path = public
as $$
  select coalesce(p_code ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$', false);
$$;
revoke all on function public.fn_family_code_is_valid(text) from public, anon, authenticated;

-- 6 symbols from a 31-symbol alphabet; rejection sampling (bytes ≥ 248 are
-- dropped) avoids modulo bias.
create or replace function public.fn_family_generate_code()
returns text
language plpgsql
volatile
set search_path = public
as $$
declare
  v_alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_code  text := '';
  v_bytes bytea;
  v_b     int;
  i       int;
begin
  while char_length(v_code) < 6 loop
    v_bytes := extensions.gen_random_bytes(16);
    for i in 0 .. 15 loop
      v_b := get_byte(v_bytes, i);
      if v_b < 248 then
        v_code := v_code || substr(v_alphabet, (v_b % 31) + 1, 1);
        exit when char_length(v_code) = 6;
      end if;
    end loop;
  end loop;
  return v_code;
end;
$$;
revoke all on function public.fn_family_generate_code() from public, anon, authenticated;

-- A group is active while its owner's family_owner entitlement is active.
create or replace function public.fn_family_is_active(p_group uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.family_groups g
      join public.subscriptions s on s.user_id = g.owner_id
     where g.id = p_group and s.family_owner_expires_at > now()
  );
$$;
revoke all on function public.fn_family_is_active(uuid) from public, anon, authenticated;
grant execute on function public.fn_family_is_active(uuid) to service_role;

create or replace function public.fn_family_user_name(p_user uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select nullif(btrim(p.name), '') from public.profiles p where p.id = p_user;
$$;
revoke all on function public.fn_family_user_name(uuid) from public, anon, authenticated;

create or replace function public.fn_family_member_ids(p_group uuid, p_role text default null)
returns uuid[]
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(array_agg(m.user_id), '{}')
    from public.family_members m
   where m.group_id = p_group and (p_role is null or m.role = p_role);
$$;
revoke all on function public.fn_family_member_ids(uuid, text) from public, anon, authenticated;

create or replace function public.fn_family_rate_limited(p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select (select count(*) from public.family_join_attempts
           where user_id = p_user and not success and attempted_at > now() - interval '15 minutes') >= 5
      or (select count(*) from public.family_join_attempts
           where user_id = p_user and not success and attempted_at > now() - interval '24 hours') >= 20;
$$;
revoke all on function public.fn_family_rate_limited(uuid) from public, anon, authenticated;

create or replace function public.fn_family_record_attempt(p_user uuid, p_success boolean)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.family_join_attempts(user_id, success) values (p_user, p_success);
$$;
revoke all on function public.fn_family_record_attempt(uuid, boolean) from public, anon, authenticated;

create or replace function public.fn_family_is_anonymous_caller()
returns boolean
language sql
stable
set search_path = public
as $$
  select coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false);
$$;
revoke all on function public.fn_family_is_anonymous_caller() from public, anon;

-- Stable "UTC instant" of a viewer-local calendar day start.
create or replace function public.fn_local_day_start(p_day date, p_offset_minutes int)
returns timestamptz
language sql
immutable
set search_path = public
as $$
  select (p_day::timestamp - make_interval(mins => coalesce(p_offset_minutes, 0))) at time zone 'UTC';
$$;
revoke all on function public.fn_local_day_start(date, int) from public, anon, authenticated;

-- =============================================================================
-- 3. Entitlement integration (replaces the P1 versions)
-- =============================================================================
create or replace function public.fn_is_premium(p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select
    exists (select 1 from public.subscriptions s
             where s.user_id = p_user and s.premium_expires_at > now())
    or exists (select 1
                 from public.family_members m
                 join public.family_groups g on g.id = m.group_id
                 join public.subscriptions s on s.user_id = g.owner_id
                where m.user_id = p_user
                  and m.role = 'member'
                  and s.family_owner_expires_at > now());
$$;
revoke all on function public.fn_is_premium(uuid) from public, anon, authenticated;
grant execute on function public.fn_is_premium(uuid) to service_role;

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
  s          public.subscriptions%rowtype;
  v_prem     boolean := public.fn_is_premium(p_user);
  v_own      boolean;
  v_group    uuid;
  v_role     text;
  v_owner    uuid;
  v_owner_s  public.subscriptions%rowtype;
begin
  select * into s from public.subscriptions where user_id = p_user;
  v_own := coalesce(s.premium_expires_at > now(), false);

  select m.group_id, m.role, g.owner_id into v_group, v_role, v_owner
    from public.family_members m join public.family_groups g on g.id = m.group_id
   where m.user_id = p_user;

  if v_own then
    return query select
      v_prem, 'own'::text, s.premium_expires_at, s.plan,
      coalesce(s.family_owner_expires_at > now(), false),
      v_group,
      case when v_role = 'member' then public.fn_family_user_name(v_owner) end,
      s.will_renew,
      coalesce(s.grace_period_expires_at > now(), false),
      s.billing_issue_detected_at is not null,
      coalesce(s.period_type = 'trial', false),
      s.management_url;
    return;
  end if;

  if v_prem and v_role = 'member' then
    select * into v_owner_s from public.subscriptions where user_id = v_owner;
    -- Members never see the owner's billing details (only the owner handles them).
    return query select
      true, 'family'::text, v_owner_s.family_owner_expires_at, coalesce(v_owner_s.plan, 'family_annual'),
      false, v_group, public.fn_family_user_name(v_owner),
      null::boolean, false, false, false,
      s.management_url;
    return;
  end if;

  return query select
    false, 'none'::text, null::timestamptz, null::text,
    coalesce(s.family_owner_expires_at > now(), false),
    v_group,
    case when v_role = 'member' then public.fn_family_user_name(v_owner) end,
    null::boolean, false, false, false,
    s.management_url;
end;
$$;
revoke all on function public.fn_entitlement_snapshot(uuid) from public, anon, authenticated;
grant execute on function public.fn_entitlement_snapshot(uuid) to service_role;

-- Fan-out: refreshing an owner also refreshes every member of their group.
create or replace function public.fn_refresh_entitlements(p_users uuid[])
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_all  uuid[];
  v_user uuid;
begin
  select coalesce(array_agg(distinct u), '{}') into v_all
    from (
      select unnest(coalesce(p_users, '{}'::uuid[])) as u
      union
      select m.user_id
        from public.family_groups g join public.family_members m on m.group_id = g.id
       where g.owner_id = any(coalesce(p_users, '{}'::uuid[]))
    ) x
   where u is not null;

  for v_user in
    select u from unnest(v_all) u where exists (select 1 from public.profiles p where p.id = u)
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

-- Owner gets a group the first time family_owner becomes active (F3).
-- Safety net: if the owner is currently a MEMBER elsewhere, leave that group.
create or replace function public.fn_family_ensure_group(p_owner uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_group     uuid;
  v_old_group uuid;
  v_old_owner uuid;
begin
  select id into v_group from public.family_groups where owner_id = p_owner;
  if v_group is not null then return v_group; end if;

  select m.group_id, g.owner_id into v_old_group, v_old_owner
    from public.family_members m join public.family_groups g on g.id = m.group_id
   where m.user_id = p_owner and m.role = 'member'
   for update of m;
  if v_old_group is not null then
    delete from public.family_members where group_id = v_old_group and user_id = p_owner;
    insert into public.family_events(group_id, user_id, actor_id, type)
    values (v_old_group, p_owner, p_owner, 'left');
    perform public.fn_push_enqueue('family_member_left', array[v_old_owner], 'family_member_left',
      jsonb_build_object('name', public.fn_family_user_name(p_owner)),
      'https://nour-community.com/family', 'family_' || v_old_group::text);
  end if;

  insert into public.family_groups(owner_id) values (p_owner)
  on conflict (owner_id) do nothing
  returning id into v_group;
  if v_group is null then
    select id into v_group from public.family_groups where owner_id = p_owner;
    return v_group;
  end if;

  insert into public.family_members(group_id, user_id, role) values (v_group, p_owner, 'owner');
  insert into public.family_events(group_id, user_id, actor_id, type) values (v_group, p_owner, p_owner, 'created');
  return v_group;
end;
$$;
revoke all on function public.fn_family_ensure_group(uuid) from public, anon, authenticated;
grant execute on function public.fn_family_ensure_group(uuid) to service_role;

-- Transitions detected by fn_rc_apply_snapshot (03 §3.6, 05 §4.3).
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
declare
  v_group   uuid;
  v_members uuid[];
begin
  if p_new_family_active and not p_old_family_active then
    perform public.fn_family_ensure_group(p_user);
  end if;

  select id into v_group from public.family_groups where owner_id = p_user;
  if v_group is null then return; end if;

  if p_old_family_active and not p_new_family_active then
    v_members := public.fn_family_member_ids(v_group, 'member');
    perform public.fn_push_enqueue('family_premium_ended', v_members, 'family_premium_ended',
      jsonb_build_object('owner_name', public.fn_family_user_name(p_user)),
      'https://nour-community.com/family', 'family_' || v_group::text);
  end if;

  if p_billing_issue_new and p_new_family_active then
    perform public.fn_push_enqueue('family_billing_issue', array[p_user], 'family_billing_issue',
      '{}'::jsonb, 'https://nour-community.com/premium?ctx=settings', 'billing_' || p_user::text);
  end if;
end;
$$;
revoke all on function public.fn_subscription_after_apply(uuid, boolean, boolean, boolean) from public, anon, authenticated;

-- =============================================================================
-- 4. Read model: overview payload (whitelisted, viewer-relative)
-- =============================================================================
create or replace function public.fn_family_overview_for(p_viewer uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_group      public.family_groups%rowtype;
  v_role       text;
  v_joined     timestamptz;
  v_active     boolean;
  v_offset     int;
  v_today      date;
  v_today_ts   timestamptz;
  v_week_ts    timestamptz;
  v_owner_sub  public.subscriptions%rowtype;
  v_members    jsonb;
  v_invites    jsonb := '[]'::jsonb;
begin
  select m.role, m.joined_at into v_role, v_joined
    from public.family_members m where m.user_id = p_viewer;
  if v_role is null then
    return jsonb_build_object('group', null);
  end if;

  select g.* into v_group
    from public.family_groups g join public.family_members m on m.group_id = g.id
   where m.user_id = p_viewer;

  v_active   := public.fn_family_is_active(v_group.id);
  v_offset   := coalesce((select tz_offset_minutes from public.profiles where id = p_viewer), 0);
  v_today    := public.fn_local_date(p_viewer);
  v_today_ts := public.fn_local_day_start(v_today, v_offset);
  v_week_ts  := public.fn_local_day_start(date_trunc('week', v_today::timestamp)::date, v_offset);
  select * into v_owner_sub from public.subscriptions where user_id = v_group.owner_id;

  select coalesce(jsonb_agg(x.j order by x.is_owner desc, x.joined_at), '[]'::jsonb) into v_members
    from (
      select m.role = 'owner' as is_owner, m.joined_at,
        jsonb_build_object(
          'user_id',        m.user_id,
          'name',           nullif(btrim(p.name), ''),
          'avatar_url',     p.avatar_url,
          'role',           m.role,
          'joined_at',      m.joined_at,
          'is_me',          m.user_id = p_viewer,
          'current_streak', case when p.last_streak_date is not null
                                  and p.last_streak_date >= public.fn_local_date(m.user_id) - 1
                                 then p.current_streak else 0 end,
          'ajr_today', coalesce((select sum(a.earned_ajr) from public.ajr_log a
                                  where a.user_id = m.user_id
                                    and a.created_at >= greatest(v_today_ts, m.joined_at)), 0),
          'ajr_week',  coalesce((select sum(a.earned_ajr) from public.ajr_log a
                                  where a.user_id = m.user_id
                                    and a.created_at >= greatest(v_week_ts, m.joined_at)), 0),
          'today', jsonb_build_object(
             'dhikr_done',        coalesce(d.dhikr_done, false),
             'quick_action_done', coalesce(d.quick_action_done, false),
             'streak_counted',    coalesce(d.streak_counted, false))
        ) as j
        from public.family_members m
        join public.profiles p on p.id = m.user_id
        left join public.daily_activity d
               on d.user_id = m.user_id and d.activity_date = public.fn_local_date(m.user_id)
       where m.group_id = v_group.id
    ) x;

  if v_role = 'owner' then
    select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'code', i.code, 'expires_at', i.expires_at)
                              order by i.created_at), '[]'::jsonb)
      into v_invites
      from public.family_invites i
     where i.group_id = v_group.id and i.status = 'pending' and i.expires_at > now();
  end if;

  return jsonb_build_object(
    'group', jsonb_build_object(
      'id',            v_group.id,
      'name',          v_group.name,
      'owner_id',      v_group.owner_id,
      'owner_name',    public.fn_family_user_name(v_group.owner_id),
      'is_active',     v_active,
      'seats_total',   5,
      'seats_used',    (select count(*) from public.family_members where group_id = v_group.id),
      'expires_at',    case when v_role = 'owner' then v_owner_sub.family_owner_expires_at end,
      'will_renew',    case when v_role = 'owner' then v_owner_sub.will_renew end,
      'billing_issue', case when v_role = 'owner' then v_owner_sub.billing_issue_detected_at is not null else false end
    ),
    'me', jsonb_build_object('user_id', p_viewer, 'role', v_role, 'joined_at', v_joined),
    'members', v_members,
    'pending_invites', v_invites,
    'active_goals', public.fn_family_goals_payload(v_group.id, false)
  );
end;
$$;
revoke all on function public.fn_family_overview_for(uuid) from public, anon, authenticated;

-- Goals list (whitelisted contributor names: current members only).
create or replace function public.fn_family_goals_payload(p_group uuid, p_include_past boolean)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id',           g.id,
      'kind',         g.kind,
      'target',       g.target,
      'progress',     g.progress,
      'status',       g.status,
      'starts_at',    g.starts_at,
      'ends_at',      g.ends_at,
      'completed_at', g.completed_at,
      'milestones',   coalesce((select jsonb_agg(ms.pct order by ms.pct)
                                  from public.family_goal_milestones ms where ms.goal_id = g.id), '[]'::jsonb),
      'contributions', coalesce((
          select jsonb_agg(jsonb_build_object(
                   'user_id', c.uid,
                   'name',    case when c.uid is not null then public.fn_family_user_name(c.uid) end,
                   'amount',  c.total) order by c.total desc)
            from (
              select case when exists (select 1 from public.family_members fm
                                        where fm.group_id = p_group and fm.user_id = gc.user_id)
                          then gc.user_id end as uid,
                     sum(gc.amount)::int as total
                from public.family_goal_contributions gc
               where gc.goal_id = g.id
               group by 1
            ) c), '[]'::jsonb)
    ) order by g.status = 'active' desc, g.created_at desc), '[]'::jsonb)
    from public.family_goals g
   where g.group_id = p_group
     and (case when p_include_past then g.created_at > now() - interval '90 days'
               else g.status = 'active' or (g.status = 'completed' and g.completed_at > now() - interval '3 days')
          end);
$$;
revoke all on function public.fn_family_goals_payload(uuid, boolean) from public, anon, authenticated;

-- =============================================================================
-- 5. Client RPCs — membership
-- =============================================================================
create or replace function public.fn_family_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  return public.fn_family_overview_for(auth.uid());
end;
$$;
revoke all on function public.fn_family_overview() from public, anon;
grant execute on function public.fn_family_overview() to authenticated;

create or replace function public.fn_family_create_invite(p_force_new boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user    uuid := auth.uid();
  v_group   public.family_groups%rowtype;
  v_used    int;
  v_recent  int;
  v_inv     public.family_invites%rowtype;
  v_try     int := 0;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;

  select * into v_group from public.family_groups where owner_id = v_user for update;
  if not found then
    -- An owner who dissolved while Family is still active restarts a group
    -- here (never while being a member of someone else's family).
    if exists (select 1 from public.subscriptions s
                where s.user_id = v_user and s.family_owner_expires_at > now())
       and not exists (select 1 from public.family_members where user_id = v_user) then
      perform public.fn_family_ensure_group(v_user);
      perform public.fn_refresh_entitlements(array[v_user]);
      select * into v_group from public.family_groups where owner_id = v_user for update;
    end if;
    if v_group.id is null then raise exception 'not_family_owner'; end if;
  end if;
  if not public.fn_family_is_active(v_group.id) then raise exception 'family_inactive'; end if;

  update public.family_invites set status = 'expired'
   where group_id = v_group.id and status = 'pending' and expires_at <= now();

  if not coalesce(p_force_new, false) then
    select * into v_inv from public.family_invites
     where group_id = v_group.id and status = 'pending' and expires_at > now()
     order by created_at desc limit 1;
    if found then
      return jsonb_build_object('invite_id', v_inv.id, 'code', v_inv.code, 'expires_at', v_inv.expires_at);
    end if;
  end if;

  select (select count(*) from public.family_members where group_id = v_group.id)
       + (select count(*) from public.family_invites
           where group_id = v_group.id and status = 'pending' and expires_at > now())
    into v_used;
  if v_used >= 5 then raise exception 'family_full'; end if;

  select count(*) into v_recent from public.family_invites
   where group_id = v_group.id and created_at > now() - interval '24 hours';
  if v_recent >= 10 then raise exception 'too_many_invites'; end if;

  loop
    v_try := v_try + 1;
    begin
      insert into public.family_invites(group_id, code, created_by)
      values (v_group.id, public.fn_family_generate_code(), v_user)
      returning * into v_inv;
      exit;
    exception when unique_violation then
      if v_try >= 5 then raise exception 'invite_generation_failed'; end if;
    end;
  end loop;

  insert into public.family_events(group_id, user_id, actor_id, type)
  values (v_group.id, null, v_user, 'invite_created');

  return jsonb_build_object('invite_id', v_inv.id, 'code', v_inv.code, 'expires_at', v_inv.expires_at);
end;
$$;
revoke all on function public.fn_family_create_invite(boolean) from public, anon;
grant execute on function public.fn_family_create_invite(boolean) to authenticated;

create or replace function public.fn_family_revoke_invite(p_invite_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user  uuid := auth.uid();
  v_group uuid;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select id into v_group from public.family_groups where owner_id = v_user;
  if v_group is null then raise exception 'not_family_owner'; end if;

  update public.family_invites set status = 'revoked'
   where id = p_invite_id and group_id = v_group and status = 'pending';
  if not found then raise exception 'invite_invalid'; end if;

  insert into public.family_events(group_id, user_id, actor_id, type)
  values (v_group, null, v_user, 'invite_revoked');
end;
$$;
revoke all on function public.fn_family_revoke_invite(uuid) from public, anon;
grant execute on function public.fn_family_revoke_invite(uuid) to authenticated;

-- Preview (rate limited: it is an oracle). Names + avatar only (R5.1).
create or replace function public.fn_family_preview_invite(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user   uuid := auth.uid();
  v_code   text := public.fn_family_normalize_code(p_code);
  v_inv    public.family_invites%rowtype;
  v_group  public.family_groups%rowtype;
  v_owner  public.profiles%rowtype;
  v_count  int;
  v_mine   uuid;
  v_status text := 'none';
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if public.fn_family_is_anonymous_caller() then
    return jsonb_build_object('ok', false, 'error', 'account_required');
  end if;
  if public.fn_family_rate_limited(v_user) then
    return jsonb_build_object('ok', false, 'error', 'too_many_attempts');
  end if;
  if not public.fn_family_code_is_valid(v_code) then
    perform public.fn_family_record_attempt(v_user, false);
    return jsonb_build_object('ok', false, 'error', 'invite_invalid');
  end if;

  select * into v_inv from public.family_invites
   where code = v_code order by (status = 'pending') desc, created_at desc limit 1;
  if not found or v_inv.status in ('revoked', 'accepted') then
    perform public.fn_family_record_attempt(v_user, false);
    return jsonb_build_object('ok', false, 'error', 'invite_invalid');
  end if;
  if v_inv.status = 'expired' or v_inv.expires_at <= now() then
    perform public.fn_family_record_attempt(v_user, false);
    return jsonb_build_object('ok', false, 'error', 'invite_expired');
  end if;

  select * into v_group from public.family_groups where id = v_inv.group_id;
  if not public.fn_family_is_active(v_group.id) then
    perform public.fn_family_record_attempt(v_user, false);
    return jsonb_build_object('ok', false, 'error', 'family_inactive');
  end if;
  select count(*) into v_count from public.family_members where group_id = v_group.id;

  select group_id into v_mine from public.family_members where user_id = v_user;
  if v_group.owner_id = v_user then v_status := 'owner_of_this';
  elsif v_mine = v_group.id then v_status := 'member_of_this';
  elsif v_mine is not null then v_status := 'in_other_family';
  end if;

  if v_count >= 5 and v_status = 'none' then
    perform public.fn_family_record_attempt(v_user, false);
    return jsonb_build_object('ok', false, 'error', 'family_full');
  end if;

  select * into v_owner from public.profiles where id = v_group.owner_id;
  perform public.fn_family_record_attempt(v_user, true);

  return jsonb_build_object('ok', true, 'data', jsonb_build_object(
    'code',             v_code,
    'owner_name',       nullif(btrim(v_owner.name), ''),
    'owner_avatar_url', v_owner.avatar_url,
    'group_name',       v_group.name,
    'member_count',     v_count,
    'seats_left',       greatest(0, 5 - v_count),
    'expires_at',       v_inv.expires_at,
    'my_status',        v_status
  ));
end;
$$;
revoke all on function public.fn_family_preview_invite(text) from public, anon;
grant execute on function public.fn_family_preview_invite(text) to authenticated;

-- The critical path (05 §5.3), one transaction.
create or replace function public.fn_family_join(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user    uuid := auth.uid();
  v_code    text := public.fn_family_normalize_code(p_code);
  v_inv     public.family_invites%rowtype;
  v_group   public.family_groups%rowtype;
  v_mine    uuid;
  v_count   int;
  v_joins   int;
  v_max     int;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if public.fn_family_is_anonymous_caller() then
    return jsonb_build_object('ok', false, 'error', 'account_required');
  end if;
  if exists (select 1 from public.profiles where id = v_user and account_type <> 'user') then
    return jsonb_build_object('ok', false, 'error', 'account_required');
  end if;
  if public.fn_family_rate_limited(v_user) then
    return jsonb_build_object('ok', false, 'error', 'too_many_attempts');
  end if;
  if not public.fn_family_code_is_valid(v_code) then
    perform public.fn_family_record_attempt(v_user, false);
    return jsonb_build_object('ok', false, 'error', 'invite_invalid');
  end if;

  select * into v_inv from public.family_invites
   where code = v_code and status = 'pending' for update;
  if not found then
    perform public.fn_family_record_attempt(v_user, false);
    if exists (select 1 from public.family_invites where code = v_code and status = 'expired') then
      return jsonb_build_object('ok', false, 'error', 'invite_expired');
    end if;
    return jsonb_build_object('ok', false, 'error', 'invite_invalid');
  end if;
  if v_inv.expires_at <= now() then
    update public.family_invites set status = 'expired' where id = v_inv.id;
    perform public.fn_family_record_attempt(v_user, false);
    return jsonb_build_object('ok', false, 'error', 'invite_expired');
  end if;

  -- Serializes concurrent joins into this group.
  select * into v_group from public.family_groups where id = v_inv.group_id for update;
  if not public.fn_family_is_active(v_group.id) then
    return jsonb_build_object('ok', false, 'error', 'family_inactive');
  end if;
  if v_group.owner_id = v_user then
    return jsonb_build_object('ok', false, 'error', 'cannot_join_own_family');
  end if;

  select group_id into v_mine from public.family_members where user_id = v_user;
  if v_mine = v_group.id then
    return jsonb_build_object('ok', false, 'error', 'already_member');
  elsif v_mine is not null then
    return jsonb_build_object('ok', false, 'error', 'already_in_family');
  end if;

  select count(*) into v_count from public.family_members where group_id = v_group.id;
  if v_count >= 5 then
    return jsonb_build_object('ok', false, 'error', 'family_full');
  end if;

  select coalesce((value #>> '{}')::int, 8) into v_max
    from public.app_config where key = 'family_max_joins_per_year';
  select count(*) into v_joins from public.family_events
   where group_id = v_group.id and type = 'joined' and created_at > now() - interval '365 days';
  if v_joins >= coalesce(v_max, 8) then
    return jsonb_build_object('ok', false, 'error', 'family_join_limit');
  end if;

  begin
    insert into public.family_members(group_id, user_id, role) values (v_group.id, v_user, 'member');
  exception
    when unique_violation then
      return jsonb_build_object('ok', false, 'error', 'already_in_family');
    when raise_exception then
      if sqlerrm = 'family_full' then
        return jsonb_build_object('ok', false, 'error', 'family_full');
      end if;
      raise;
  end;

  update public.family_invites
     set status = 'accepted', accepted_by = v_user, accepted_at = now()
   where id = v_inv.id;
  insert into public.family_events(group_id, user_id, actor_id, type) values (v_group.id, v_user, v_user, 'joined');
  perform public.fn_family_record_attempt(v_user, true);
  perform public.fn_refresh_entitlements(array[v_user]);
  perform public.fn_push_enqueue('family_member_joined', array[v_group.owner_id], 'family_member_joined',
    jsonb_build_object('name', public.fn_family_user_name(v_user)),
    'https://nour-community.com/family', 'family_' || v_group.id::text);

  return jsonb_build_object('ok', true, 'data', public.fn_family_overview_for(v_user));
end;
$$;
revoke all on function public.fn_family_join(text) from public, anon;
grant execute on function public.fn_family_join(text) to authenticated;

create or replace function public.fn_family_leave()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user  uuid := auth.uid();
  v_group uuid;
  v_role  text;
  v_owner uuid;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select m.group_id, m.role, g.owner_id into v_group, v_role, v_owner
    from public.family_members m join public.family_groups g on g.id = m.group_id
   where m.user_id = v_user
   for update of m;
  if v_group is null then raise exception 'not_family_member'; end if;
  if v_role = 'owner' then raise exception 'owner_cannot_leave'; end if;

  delete from public.family_members where group_id = v_group and user_id = v_user;
  insert into public.family_events(group_id, user_id, actor_id, type) values (v_group, v_user, v_user, 'left');
  perform public.fn_refresh_entitlements(array[v_user]);
  perform public.fn_push_enqueue('family_member_left', array[v_owner], 'family_member_left',
    jsonb_build_object('name', public.fn_family_user_name(v_user)),
    'https://nour-community.com/family', 'family_' || v_group::text);
end;
$$;
revoke all on function public.fn_family_leave() from public, anon;
grant execute on function public.fn_family_leave() to authenticated;

create or replace function public.fn_family_remove_member(p_user uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_caller uuid := auth.uid();
  v_group  uuid;
begin
  if v_caller is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select id into v_group from public.family_groups where owner_id = v_caller for update;
  if v_group is null then raise exception 'not_family_owner'; end if;

  delete from public.family_members
   where group_id = v_group and user_id = p_user and role = 'member';
  if not found then raise exception 'not_family_member'; end if;

  insert into public.family_events(group_id, user_id, actor_id, type) values (v_group, p_user, v_caller, 'removed');
  perform public.fn_refresh_entitlements(array[p_user]);
  perform public.fn_push_enqueue('family_removed', array[p_user], 'family_removed',
    jsonb_build_object('owner_name', public.fn_family_user_name(v_caller)),
    'https://nour-community.com/family', null);
end;
$$;
revoke all on function public.fn_family_remove_member(uuid) from public, anon;
grant execute on function public.fn_family_remove_member(uuid) to authenticated;

create or replace function public.fn_family_dissolve()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user    uuid := auth.uid();
  v_group   uuid;
  v_members uuid[];
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select id into v_group from public.family_groups where owner_id = v_user for update;
  if v_group is null then raise exception 'not_family_owner'; end if;

  v_members := public.fn_family_member_ids(v_group, 'member');
  perform public.fn_push_enqueue('family_dissolved', v_members, 'family_dissolved',
    jsonb_build_object('owner_name', public.fn_family_user_name(v_user)),
    'https://nour-community.com/family', null);
  delete from public.family_groups where id = v_group;      -- cascades members/invites/goals
  perform public.fn_refresh_entitlements(v_members || v_user);
end;
$$;
revoke all on function public.fn_family_dissolve() from public, anon;
grant execute on function public.fn_family_dissolve() to authenticated;

create or replace function public.fn_family_rename(p_name text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user  uuid := auth.uid();
  v_name  text := nullif(btrim(coalesce(p_name, '')), '');
  v_group uuid;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if v_name is not null and char_length(v_name) > 40 then raise exception 'invalid_name'; end if;
  update public.family_groups set name = v_name where owner_id = v_user returning id into v_group;
  if v_group is null then raise exception 'not_family_owner'; end if;
  insert into public.family_events(group_id, user_id, actor_id, type) values (v_group, null, v_user, 'renamed');
end;
$$;
revoke all on function public.fn_family_rename(text) from public, anon;
grant execute on function public.fn_family_rename(text) to authenticated;

-- =============================================================================
-- 6. Leaderboard (top 5, inside the family only — D9 / R5.4)
-- =============================================================================
create or replace function public.fn_family_leaderboard(p_period text)
returns table (rank int, user_id uuid, name text, avatar_url text, ajr bigint, is_me boolean)
language plpgsql
stable
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
  v_user   uuid := auth.uid();
  v_group  uuid;
  v_offset int;
  v_today  date;
  v_start  timestamptz;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if p_period is null or p_period not in ('week', 'month', 'all') then raise exception 'invalid_period'; end if;
  select m.group_id into v_group from public.family_members m where m.user_id = v_user;
  if v_group is null then raise exception 'not_family_member'; end if;

  v_offset := coalesce((select tz_offset_minutes from public.profiles where id = v_user), 0);
  v_today  := public.fn_local_date(v_user);
  v_start  := case p_period
                when 'week'  then public.fn_local_day_start(date_trunc('week',  v_today::timestamp)::date, v_offset)
                when 'month' then public.fn_local_day_start(date_trunc('month', v_today::timestamp)::date, v_offset)
                else null
              end;

  return query
  with totals as (
    select m.user_id as uid,
           nullif(btrim(p.name), '') as uname,
           p.avatar_url as uavatar,
           coalesce((select sum(a.earned_ajr) from public.ajr_log a
                      where a.user_id = m.user_id
                        and a.created_at >= greatest(coalesce(v_start, m.joined_at), m.joined_at)), 0)::bigint as total
      from public.family_members m
      join public.profiles p on p.id = m.user_id
     where m.group_id = v_group
  )
  select (rank() over (order by t.total desc))::int, t.uid, t.uname, t.uavatar, t.total, t.uid = v_user
    from totals t
   order by 1, t.uname nulls last, t.uid
   limit 5;
end;
$$;
revoke all on function public.fn_family_leaderboard(text) from public, anon;
grant execute on function public.fn_family_leaderboard(text) to authenticated;

create or replace function public.fn_family_goals(p_include_past boolean default false)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_group uuid;
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select group_id into v_group from public.family_members where user_id = auth.uid();
  if v_group is null then raise exception 'not_family_member'; end if;
  return public.fn_family_goals_payload(v_group, coalesce(p_include_past, false));
end;
$$;
revoke all on function public.fn_family_goals(boolean) from public, anon;
grant execute on function public.fn_family_goals(boolean) to authenticated;

-- =============================================================================
-- 7. Account deletion (R8.3): owner → dissolve + notify; member → notify owner.
-- =============================================================================
create or replace function public.fn_profiles_family_before_delete()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_group   uuid;
  v_members uuid[];
  v_role    text;
  v_owner   uuid;
begin
  select id into v_group from public.family_groups where owner_id = old.id;
  if v_group is not null then
    v_members := public.fn_family_member_ids(v_group, 'member');
    perform public.fn_push_enqueue('family_dissolved', v_members, 'family_dissolved',
      jsonb_build_object('owner_name', nullif(btrim(old.name), '')),
      'https://nour-community.com/family', null);
    delete from public.family_groups where id = v_group;
    perform public.fn_refresh_entitlements(v_members);
    return old;
  end if;

  select m.role, g.owner_id into v_role, v_owner
    from public.family_members m join public.family_groups g on g.id = m.group_id
   where m.user_id = old.id;
  if v_role = 'member' then
    perform public.fn_push_enqueue('family_member_left', array[v_owner], 'family_member_left',
      jsonb_build_object('name', nullif(btrim(old.name), '')),
      'https://nour-community.com/family', null);
  end if;
  return old;
end;
$$;
revoke all on function public.fn_profiles_family_before_delete() from public, anon, authenticated;

drop trigger if exists trg_profiles_family_before_delete on public.profiles;
create trigger trg_profiles_family_before_delete
  before delete on public.profiles
  for each row execute function public.fn_profiles_family_before_delete();
