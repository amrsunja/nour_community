-- =============================================================================
-- Family Pack — top-5 leaderboard (05_FAMILY_PACK.md §8; 07 §2.1)
-- Migration under test: 20261110000500_family_pack.sql
--
-- Seeded ajr_log across two timezones (viewer O at UTC+4, viewer M at UTC−5)
-- with rows exactly on the period edges of the VIEWER's local calendar:
--   Sunday 23:59 local  → not in "week";  Monday 00:00 local → in "week"
--   last day 23:59      → not in "month"; 1st 00:00 local    → in "month"
--   one day before joined_at → never counted ("all" = since joined_at)
-- Each edge row has its own decimal digit so a single sum tells which rows
-- were counted, whatever today's date is. Big "now" rows fix the ranking.
--
-- Run: supabase test db
-- =============================================================================
begin;
create extension if not exists pgtap with schema extensions;
select plan(37);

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

-- Independent calendar maths (UTC instants of local period starts).
create or replace function nour_test.local_today(p_offset int)
returns date language sql stable as $$
  select ((now() at time zone 'utc') + make_interval(mins => p_offset))::date;
$$;
create or replace function nour_test.local_midnight(p_day date, p_offset int)
returns timestamptz language sql stable as $$
  select (p_day::timestamp - make_interval(mins => p_offset)) at time zone 'utc';
$$;
create or replace function nour_test.week_start(p_offset int)            -- ISO Monday 00:00 local
returns timestamptz language sql stable as $$
  select nour_test.local_midnight(
    nour_test.local_today(p_offset) - (extract(isodow from nour_test.local_today(p_offset))::int - 1), p_offset);
$$;
create or replace function nour_test.month_start(p_offset int)           -- 1st of month 00:00 local
returns timestamptz language sql stable as $$
  select nour_test.local_midnight(
    make_date(extract(year from nour_test.local_today(p_offset))::int,
              extract(month from nour_test.local_today(p_offset))::int, 1), p_offset);
$$;
-- Manual SQL sums (the acceptance criterion): per member of the viewer's
-- family, sum(ajr) since greatest(viewer period start, joined_at).
create or replace function nour_test.expected(p_viewer uuid, p_period text)
returns jsonb language sql stable security definer set search_path = public as $$
  with v as (
    select m.group_id, p.tz_offset_minutes as off
      from public.family_members m join public.profiles p on p.id = m.user_id
     where m.user_id = p_viewer
  ), s as (
    select case p_period when 'week'  then nour_test.week_start(v.off)
                         when 'month' then nour_test.month_start(v.off)
                         else '-infinity'::timestamptz end as start_ts, v.group_id
      from v
  )
  select jsonb_object_agg(m.user_id, coalesce((
           select sum(a.earned_ajr) from public.ajr_log a
            where a.user_id = m.user_id and a.created_at >= greatest(s.start_ts, m.joined_at)), 0))
    from s join public.family_members m on m.group_id = s.group_id;
$$;
create or replace function nour_test.actual(p_period text)
returns jsonb language sql stable as $$
  select jsonb_object_agg(user_id, ajr) from public.fn_family_leaderboard(p_period);
$$;
-- Decimal digit k of n (which seeded edge rows were counted).
create or replace function nour_test.digit(n bigint, k int)
returns int language sql immutable as $$ select ((n / (10::bigint ^ k)::bigint) % 10)::int $$;

create or replace function nour_test.lb(p_period text, p_user uuid)
returns bigint language sql stable as $$
  select ajr from public.fn_family_leaderboard(p_period) where user_id = p_user;
$$;

-- People: O (owner, UTC+4), M (member, UTC−5), K (member, UTC+0), X (outsider)
select nour_test.new_user('e0000000-0000-4000-8000-000000000001', 'Omar',  240);
select nour_test.new_user('e0000000-0000-4000-8000-000000000002', 'Musa', -300);
select nour_test.new_user('e0000000-0000-4000-8000-000000000003', 'Kenza',   0);
select nour_test.new_user('e0000000-0000-4000-8000-0000000000ff', 'Outsider', 0);

select nour_test.give_family('e0000000-0000-4000-8000-000000000001', now() + interval '1 year');
select nour_test.join_family('e0000000-0000-4000-8000-000000000001', 'e0000000-0000-4000-8000-000000000002');
reset role;
select nour_test.join_family('e0000000-0000-4000-8000-000000000001', 'e0000000-0000-4000-8000-000000000003');
reset role;

-- Everyone "joined" well before all the period starts used below.
update public.family_members
   set joined_at = least(nour_test.week_start(240), nour_test.month_start(240),
                         nour_test.week_start(-300), nour_test.month_start(-300)) - interval '3 days'
 where group_id = (select id from public.family_groups where owner_id = 'e0000000-0000-4000-8000-000000000001');

-- Seeds. digit 0: Sunday 23:59 local, 1: Monday 00:00 local,
--        digit 2: last day of previous month 23:59, 3: 1st 00:00 local,
--        digit 4: one day before joined_at.
create or replace function nour_test.seed(p_user uuid, p_edges_offset int, p_big int)
returns void language sql as $$
  insert into public.ajr_log (user_id, earned_ajr, source, created_at)
  select p_user, x.amount, 'manual', x.ts
    from (values
      (1,     nour_test.week_start(p_edges_offset)  - interval '1 minute'),
      (10,    nour_test.week_start(p_edges_offset)),
      (100,   nour_test.month_start(p_edges_offset) - interval '1 minute'),
      (1000,  nour_test.month_start(p_edges_offset)),
      (10000, (select joined_at from public.family_members where user_id = p_user) - interval '1 day'),
      (p_big, now())
    ) as x(amount, ts);
$$;
-- O's rows sit on O's (UTC+4) edges; M's and K's on M's (UTC−5) edges.
select nour_test.seed('e0000000-0000-4000-8000-000000000001',  240, 3000000);
select nour_test.seed('e0000000-0000-4000-8000-000000000002', -300, 2000000);
select nour_test.seed('e0000000-0000-4000-8000-000000000003', -300, 2000000);
insert into public.ajr_log (user_id, earned_ajr, source) values ('e0000000-0000-4000-8000-0000000000ff', 9000000, 'manual');

-- ===========================================================================
-- Viewer O (UTC+4)
-- ===========================================================================
select nour_test.login('e0000000-0000-4000-8000-000000000001');

select is(nour_test.digit(nour_test.lb('week', 'e0000000-0000-4000-8000-000000000001'), 0), 0,
  'O week: Sunday 23:59 local (UTC+4) is NOT counted');
select is(nour_test.digit(nour_test.lb('week', 'e0000000-0000-4000-8000-000000000001'), 1), 1,
  'O week: Monday 00:00 local (UTC+4) IS counted');
select is(nour_test.digit(nour_test.lb('week', 'e0000000-0000-4000-8000-000000000001'), 4), 0,
  'O week: ajr before joined_at is not counted');
select is(nour_test.digit(nour_test.lb('month', 'e0000000-0000-4000-8000-000000000001'), 2), 0,
  'O month: last day 23:59 local is NOT counted');
select is(nour_test.digit(nour_test.lb('month', 'e0000000-0000-4000-8000-000000000001'), 3), 1,
  'O month: 1st 00:00 local IS counted');
select is(nour_test.lb('all', 'e0000000-0000-4000-8000-000000000001'), 3001111::bigint,
  'O all: everything since joined_at, nothing before');

select is(nour_test.actual('week'),  nour_test.expected('e0000000-0000-4000-8000-000000000001', 'week'),
  'viewer O, week: every member matches the manual SQL sum');
select is(nour_test.actual('month'), nour_test.expected('e0000000-0000-4000-8000-000000000001', 'month'),
  'viewer O, month: every member matches the manual SQL sum');
select is(nour_test.actual('all'),   nour_test.expected('e0000000-0000-4000-8000-000000000001', 'all'),
  'viewer O, all: every member matches the manual SQL sum');

select is((select array_agg(row(rank, user_id, is_me)::text order by rank, name)
             from public.fn_family_leaderboard('week')),
  array['(1,e0000000-0000-4000-8000-000000000001,t)',
        '(2,e0000000-0000-4000-8000-000000000003,f)',
        '(2,e0000000-0000-4000-8000-000000000002,f)'],
  'ranks: ties share a rank, stable by name; is_me marks the caller');
select is((select array_agg(name order by ordinality)
             from public.fn_family_leaderboard('all') with ordinality),
  array['Omar', 'Kenza', 'Musa'], 'rows come ordered by rank then name');
select is((select count(*)::int from public.fn_family_leaderboard('all')
            where user_id = 'e0000000-0000-4000-8000-0000000000ff'), 0, 'outsiders never appear');
select is((select max(rank) from public.fn_family_leaderboard('month')), 2, 'month ranks: 1, 2, 2');

-- The overview's per-member ajr_week uses the same viewer-local week.
select is((select jsonb_object_agg(m ->> 'user_id', (m ->> 'ajr_week')::bigint)
             from jsonb_array_elements(public.fn_family_overview() -> 'members') m),
  nour_test.actual('week'), 'overview ajr_week = leaderboard week (viewer-local)');
select is((select (m ->> 'ajr_today')::bigint
             from jsonb_array_elements(public.fn_family_overview() -> 'members') m
            where m ->> 'user_id' = 'e0000000-0000-4000-8000-000000000001'),
  (select sum(earned_ajr)::bigint from public.ajr_log
    where user_id = 'e0000000-0000-4000-8000-000000000001'
      and created_at >= nour_test.local_midnight(nour_test.local_today(240), 240)),
  'overview ajr_today = ajr since local midnight (UTC+4)');
reset role;

-- ===========================================================================
-- Viewer M (UTC−5): the same rows, the other timezone's edges
-- ===========================================================================
select nour_test.login('e0000000-0000-4000-8000-000000000002');

select is(nour_test.digit(nour_test.lb('week', 'e0000000-0000-4000-8000-000000000002'), 0), 0,
  'M week: Sunday 23:59 local (UTC−5) is NOT counted');
select is(nour_test.digit(nour_test.lb('week', 'e0000000-0000-4000-8000-000000000002'), 1), 1,
  'M week: Monday 00:00 local (UTC−5) IS counted');
select is(nour_test.digit(nour_test.lb('week', 'e0000000-0000-4000-8000-000000000003'), 0), 0,
  'M week: K''s row at Sunday 23:59 (M''s local time) is NOT counted');
select is(nour_test.digit(nour_test.lb('week', 'e0000000-0000-4000-8000-000000000003'), 1), 1,
  'M week: K''s row at Monday 00:00 (M''s local time) IS counted');
select is(nour_test.digit(nour_test.lb('month', 'e0000000-0000-4000-8000-000000000002'), 2), 0,
  'M month: last day 23:59 local is NOT counted');
select is(nour_test.digit(nour_test.lb('month', 'e0000000-0000-4000-8000-000000000002'), 3), 1,
  'M month: 1st 00:00 local IS counted');
select is(nour_test.lb('all', 'e0000000-0000-4000-8000-000000000002'), 2001111::bigint, 'M all: since joined_at only');

select is(nour_test.actual('week'),  nour_test.expected('e0000000-0000-4000-8000-000000000002', 'week'),
  'viewer M, week: every member matches the manual SQL sum');
select is(nour_test.actual('month'), nour_test.expected('e0000000-0000-4000-8000-000000000002', 'month'),
  'viewer M, month: every member matches the manual SQL sum');
select is(nour_test.actual('all'),   nour_test.expected('e0000000-0000-4000-8000-000000000002', 'all'),
  'viewer M, all: every member matches the manual SQL sum');
select is((select array_agg(row(rank, user_id, is_me)::text order by rank, name)
             from public.fn_family_leaderboard('all')),
  array['(1,e0000000-0000-4000-8000-000000000001,f)',
        '(2,e0000000-0000-4000-8000-000000000003,f)',
        '(2,e0000000-0000-4000-8000-000000000002,t)'],
  'viewer M: same ranking, is_me follows the caller');
reset role;

-- ===========================================================================
-- "all" counts only since joined_at
-- ===========================================================================
update public.family_members set joined_at = now() - interval '1 second'
 where user_id = 'e0000000-0000-4000-8000-000000000003';
select nour_test.login('e0000000-0000-4000-8000-000000000002');
select is(nour_test.lb('all', 'e0000000-0000-4000-8000-000000000003'), 2000000::bigint,
  'K re-joined 1 s ago: "all" only counts ajr since that join');
select is(nour_test.lb('week', 'e0000000-0000-4000-8000-000000000003'), 2000000::bigint,
  'K re-joined 1 s ago: "week" is bounded by joined_at too');
select is((select array_agg(row(rank, user_id)::text order by rank)
             from public.fn_family_leaderboard('all')),
  array['(1,e0000000-0000-4000-8000-000000000001)',
        '(2,e0000000-0000-4000-8000-000000000002)',
        '(3,e0000000-0000-4000-8000-000000000003)'],
  'tie broken once K''s pre-join ajr is excluded');
select is(nour_test.actual('all'), nour_test.expected('e0000000-0000-4000-8000-000000000002', 'all'),
  'still matches the manual SQL sum');
reset role;

-- No ajr at all → 0, not NULL; members without activity still listed.
select nour_test.new_user('e0000000-0000-4000-8000-000000000004', 'Zayd', 0);
select nour_test.join_family('e0000000-0000-4000-8000-000000000001', 'e0000000-0000-4000-8000-000000000004');
select is(nour_test.lb('week', 'e0000000-0000-4000-8000-000000000004'), 0::bigint, 'a member without ajr shows 0');
select is((select rank from public.fn_family_leaderboard('week') where user_id = 'e0000000-0000-4000-8000-000000000004'), 4,
  '... ranked last');
reset role;

-- Top 5 at most (owner + 4 members fill the group).
select nour_test.new_user('e0000000-0000-4000-8000-000000000005', 'Yusuf', 0);
select nour_test.join_family('e0000000-0000-4000-8000-000000000001', 'e0000000-0000-4000-8000-000000000005');
select is((select count(*)::int from public.fn_family_leaderboard('all')), 5, 'a full family returns 5 rows');
reset role;

-- A member who left disappears from the ranking.
select nour_test.login('e0000000-0000-4000-8000-000000000005');
select public.fn_family_leave();
select throws_ok($$select * from public.fn_family_leaderboard('week')$$, 'not_family_member',
  'an ex-member gets not_family_member');
reset role;
select nour_test.login('e0000000-0000-4000-8000-000000000001');
select is((select count(*)::int from public.fn_family_leaderboard('all')
            where user_id = 'e0000000-0000-4000-8000-000000000005'), 0, 'an ex-member is no longer ranked');

-- An inactive family still shows its history (group is kept, F6).
reset role;
select nour_test.give_family('e0000000-0000-4000-8000-000000000001', now() - interval '1 minute');
select nour_test.login('e0000000-0000-4000-8000-000000000002');
select is(nour_test.lb('all', 'e0000000-0000-4000-8000-000000000002'), 2001111::bigint,
  'inactive family: the leaderboard still works for members');
select is(nour_test.digit(nour_test.lb('all', 'e0000000-0000-4000-8000-000000000001'), 4), 0,
  'inactive family: pre-join ajr still excluded');
reset role;

select * from finish();
rollback;
