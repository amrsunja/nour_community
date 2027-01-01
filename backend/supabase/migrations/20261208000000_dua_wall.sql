-- =============================================================================
-- Dua Wall (Mur des Dua)
-- Why: signed quote Devis AD202610-12 §"Mur des Dua" (docs/devis_v2_coran_dua_widgets_fr.md §2.2)
--      + docs/v2_premium/02_SECURITY_RULES.md.
--
--   * Publishing is Premium only (hard gate: fn_is_premium in the RPC).
--     Free users see the wall and can say Ameen.
--   * One dua per day per user, reset at the user's local midnight
--     (fn_local_date), enforced by a primary key (dua_wall_daily_posts).
--   * No prior moderation: a dua is published immediately and goes
--     "under_review" (off the wall) on the 2nd report
--     (app_config.dua_wall_report_threshold).
--   * Feed: only the viewer's languages, unseen duas first then the ones seen
--     before this session, keyset pagination on (created_at, id).
--   * One Ameen per user and dua (primary key). The author gets a push
--     (`dua_ameen`, muted by profiles.push_prefs.dua_ameen = false) when Premium.
--   * Admins restore or remove reported duas; every decision is logged.
--
-- Every table is RLS-on with NO client policy: all access goes through the
-- SECURITY DEFINER functions below, which return whitelisted columns only
-- (an anonymous dua never exposes its author).
-- =============================================================================

-- =============================================================================
-- 1. Types & config
-- =============================================================================
do $$ begin
  create type public.dua_wall_status as enum ('published', 'under_review', 'removed');
exception when duplicate_object then null; end $$;

insert into public.app_config (key, value) values
  ('dua_wall_report_threshold', '2'::jsonb)
on conflict (key) do nothing;

-- =============================================================================
-- 2. Tables
-- =============================================================================
create table if not exists public.dua_wall_posts (
  id            uuid primary key default gen_random_uuid(),
  author_id     uuid not null references public.profiles(id) on delete cascade,
  body          text not null check (char_length(btrim(body)) between 3 and 280),
  language      text not null check (language in ('en','fr','ar','de','nl','tr','id','ur','bn','ms','ru')),
  is_anonymous  boolean not null default false,
  status        public.dua_wall_status not null default 'published',
  ameen_count   integer not null default 0 check (ameen_count >= 0),
  report_count  integer not null default 0 check (report_count >= 0),   -- unresolved reports
  local_day     date not null,                                          -- author's local day at posting
  edited_at     timestamptz,
  reviewed_at   timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

drop trigger if exists trg_dua_wall_posts_updated_at on public.dua_wall_posts;
create trigger trg_dua_wall_posts_updated_at
  before update on public.dua_wall_posts
  for each row execute function public.set_updated_at();

-- Feed keyset index (published only, per language, newest first).
create index if not exists dua_wall_posts_feed_idx
  on public.dua_wall_posts (language, created_at desc, id desc)
  where status = 'published';
create index if not exists dua_wall_posts_author_idx
  on public.dua_wall_posts (author_id, created_at desc, id desc);
create index if not exists dua_wall_posts_review_idx
  on public.dua_wall_posts (status, updated_at desc)
  where status <> 'published';

-- One post per user and local day. Kept when the dua is deleted, so deleting
-- and re-posting can't bypass the daily limit.
create table if not exists public.dua_wall_daily_posts (
  user_id    uuid not null references public.profiles(id) on delete cascade,
  local_day  date not null,
  created_at timestamptz not null default now(),
  primary key (user_id, local_day)
);

create table if not exists public.dua_wall_ameens (
  dua_id     uuid not null references public.dua_wall_posts(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (dua_id, user_id)
);
create index if not exists dua_wall_ameens_user_idx on public.dua_wall_ameens (user_id);

-- What the viewer has already seen (drives "unseen first").
create table if not exists public.dua_wall_views (
  user_id  uuid not null references public.profiles(id) on delete cascade,
  dua_id   uuid not null references public.dua_wall_posts(id) on delete cascade,
  seen_at  timestamptz not null default now(),
  primary key (user_id, dua_id)
);
create index if not exists dua_wall_views_dua_idx on public.dua_wall_views (dua_id);

create table if not exists public.dua_wall_reports (
  dua_id      uuid not null references public.dua_wall_posts(id) on delete cascade,
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  reason      text not null check (reason in ('inappropriate','offensive','spam','other')),
  details     text check (details is null or char_length(details) <= 280),
  resolved    boolean not null default false,          -- true once an admin restored the dua
  created_at  timestamptz not null default now(),
  primary key (dua_id, reporter_id)
);

-- Audit log of admin decisions. No FK cascade to the dua: the log survives.
create table if not exists public.dua_wall_moderation_log (
  id            bigserial primary key,
  dua_id        uuid references public.dua_wall_posts(id) on delete set null,
  admin_id      uuid references public.profiles(id) on delete set null,
  action        text not null check (action in ('restore','remove')),
  note          text check (note is null or char_length(note) <= 500),
  report_count  integer not null default 0,
  body_snapshot text,
  created_at    timestamptz not null default now()
);

-- RLS on, no client policy (R2.1 / R2.2): RPC only.
alter table public.dua_wall_posts          enable row level security;
alter table public.dua_wall_daily_posts    enable row level security;
alter table public.dua_wall_ameens         enable row level security;
alter table public.dua_wall_views          enable row level security;
alter table public.dua_wall_reports        enable row level security;
alter table public.dua_wall_moderation_log enable row level security;

revoke all on table public.dua_wall_posts          from anon, authenticated;
revoke all on table public.dua_wall_daily_posts    from anon, authenticated;
revoke all on table public.dua_wall_ameens         from anon, authenticated;
revoke all on table public.dua_wall_views          from anon, authenticated;
revoke all on table public.dua_wall_reports        from anon, authenticated;
revoke all on table public.dua_wall_moderation_log from anon, authenticated;
revoke all on sequence public.dua_wall_moderation_log_id_seq from anon, authenticated;

-- =============================================================================
-- 3. Internal helpers (never client-callable)
-- =============================================================================

-- Keep only supported language codes; never empty (falls back to 'en').
create or replace function public.fn_dua_wall_languages(p_languages text[])
returns text[]
language sql
immutable
set search_path = public
as $$
  select coalesce(
    nullif(array(
      select distinct lower(btrim(l))
        from unnest(coalesce(p_languages, '{}'::text[])) l
       where lower(btrim(l)) in ('en','fr','ar','de','nl','tr','id','ur','bn','ms','ru')
    ), '{}'::text[]),
    array['en']
  );
$$;
revoke all on function public.fn_dua_wall_languages(text[]) from public, anon, authenticated;

create or replace function public.fn_dua_wall_is_anonymous_caller()
returns boolean
language sql
stable
set search_path = public
as $$
  select coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false);
$$;
revoke all on function public.fn_dua_wall_is_anonymous_caller() from public, anon, authenticated;

create or replace function public.fn_dua_wall_report_threshold()
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select greatest(1, coalesce(
    (select (value #>> '{}')::int from public.app_config where key = 'dua_wall_report_threshold'), 2));
$$;
revoke all on function public.fn_dua_wall_report_threshold() from public, anon, authenticated;

-- Shape returned to the author (Mes duas / after posting).
create or replace function public.fn_dua_wall_my_json(p public.dua_wall_posts)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'id',           p.id,
    'body',         p.body,
    'language',     p.language,
    'is_anonymous', p.is_anonymous,
    'status',       p.status,
    'ameen_count',  p.ameen_count,
    'created_at',   p.created_at,
    'edited_at',    p.edited_at
  );
$$;
revoke all on function public.fn_dua_wall_my_json(public.dua_wall_posts) from public, anon, authenticated;

-- =============================================================================
-- 4. Client RPCs
-- =============================================================================

-- ---------------------------------------------------------------------------
-- Can I post today? (drives the Create button; the post RPC re-checks.)
-- ---------------------------------------------------------------------------
create or replace function public.fn_dua_wall_my_status()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_day  date;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  v_day := public.fn_local_date(v_user);
  return jsonb_build_object(
    'is_premium',    public.fn_is_premium(v_user),
    'posted_today',  exists (select 1 from public.dua_wall_daily_posts d
                              where d.user_id = v_user and d.local_day = v_day)
  );
end;
$$;
revoke all on function public.fn_dua_wall_my_status() from public, anon;
grant execute on function public.fn_dua_wall_my_status() to authenticated;

-- ---------------------------------------------------------------------------
-- Publish (Premium only, one per local day). Published immediately.
-- ---------------------------------------------------------------------------
create or replace function public.fn_dua_wall_post(p_body text, p_is_anonymous boolean, p_language text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_body text := btrim(coalesce(p_body, ''));
  v_lang text := (public.fn_dua_wall_languages(array[p_language]))[1];
  v_day  date;
  v_row  public.dua_wall_posts;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if public.fn_dua_wall_is_anonymous_caller() then raise exception 'account_required'; end if;
  if not public.fn_is_premium(v_user) then raise exception 'premium_required'; end if;
  if char_length(v_body) < 3 or char_length(v_body) > 280 then raise exception 'dua_invalid_length'; end if;

  v_day := public.fn_local_date(v_user);

  begin
    insert into public.dua_wall_daily_posts (user_id, local_day) values (v_user, v_day);
  exception when unique_violation then
    raise exception 'dua_daily_limit';
  end;
  -- Housekeeping: older days are useless for the limit.
  delete from public.dua_wall_daily_posts where user_id = v_user and local_day < v_day - 2;

  insert into public.dua_wall_posts (author_id, body, language, is_anonymous, local_day)
  values (v_user, v_body, v_lang, coalesce(p_is_anonymous, false), v_day)
  returning * into v_row;

  return public.fn_dua_wall_my_json(v_row);
end;
$$;
revoke all on function public.fn_dua_wall_post(text, boolean, text) from public, anon;
grant execute on function public.fn_dua_wall_post(text, boolean, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Edit my dua (text and/or anonymity). Premium required, like publishing.
-- A dua under review stays under review; a removed dua can't be edited.
-- ---------------------------------------------------------------------------
create or replace function public.fn_dua_wall_update(p_id uuid, p_body text, p_is_anonymous boolean)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_body text := btrim(coalesce(p_body, ''));
  v_row  public.dua_wall_posts;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not public.fn_is_premium(v_user) then raise exception 'premium_required'; end if;
  if char_length(v_body) < 3 or char_length(v_body) > 280 then raise exception 'dua_invalid_length'; end if;

  update public.dua_wall_posts p
     set body         = v_body,
         is_anonymous = coalesce(p_is_anonymous, p.is_anonymous),
         edited_at    = case when p.body is distinct from v_body then now() else p.edited_at end
   where p.id = p_id
     and p.author_id = v_user
     and p.status <> 'removed'
  returning * into v_row;

  if v_row.id is null then raise exception 'dua_not_found'; end if;
  return public.fn_dua_wall_my_json(v_row);
end;
$$;
revoke all on function public.fn_dua_wall_update(uuid, text, boolean) from public, anon;
grant execute on function public.fn_dua_wall_update(uuid, text, boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- Delete my dua (always allowed, even after Premium ends). The daily slot is
-- NOT given back (dua_wall_daily_posts is kept).
-- ---------------------------------------------------------------------------
create or replace function public.fn_dua_wall_delete(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  delete from public.dua_wall_posts where id = p_id and author_id = v_user;
  if not found then raise exception 'dua_not_found'; end if;
end;
$$;
revoke all on function public.fn_dua_wall_delete(uuid) from public, anon;
grant execute on function public.fn_dua_wall_delete(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- My duas (history, Ameen count, status). Admin-removed duas are hidden.
-- ---------------------------------------------------------------------------
create or replace function public.fn_dua_wall_my_duas(
  p_cursor_created_at timestamptz default null,
  p_cursor_id         uuid default null,
  p_limit             integer default 20
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_user  uuid := auth.uid();
  v_limit int := greatest(1, least(coalesce(p_limit, 20), 50));
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  return coalesce((
    select jsonb_agg(t.j order by t.created_at desc, t.id desc)
      from (
        select public.fn_dua_wall_my_json(x) as j, x.created_at, x.id
          from public.dua_wall_posts x
         where x.author_id = v_user
           and x.status <> 'removed'
           and (p_cursor_created_at is null or (x.created_at, x.id) < (p_cursor_created_at, p_cursor_id))
         order by x.created_at desc, x.id desc
         limit v_limit
      ) t
  ), '[]'::jsonb);
end;
$$;
revoke all on function public.fn_dua_wall_my_duas(timestamptz, uuid, integer) from public, anon;
grant execute on function public.fn_dua_wall_my_duas(timestamptz, uuid, integer) to authenticated;

-- ---------------------------------------------------------------------------
-- The wall.
--
--   p_languages      viewer's languages (app + device), filtered server-side.
--   p_session_start  when the viewer opened the wall. "Seen" means seen BEFORE
--                    this instant, so marking duas seen while swiping never
--                    reorders or duplicates the current session.
--   cursor           (p_cursor_seen, p_cursor_created_at, p_cursor_id) of the
--                    last row received; null created_at = first page.
--
-- Segment 1: unseen duas, newest first. Segment 2 (once segment 1 is empty):
-- duas seen before the session, newest first. The viewer's own duas and the
-- duas they reported are never shown. Author columns are null when anonymous.
-- ---------------------------------------------------------------------------
create or replace function public.fn_dua_wall_feed(
  p_languages         text[],
  p_session_start     timestamptz,
  p_cursor_seen       boolean default false,
  p_cursor_created_at timestamptz default null,
  p_cursor_id         uuid default null,
  p_limit             integer default 20
)
returns table (
  id                uuid,
  body              text,
  language          text,
  is_anonymous      boolean,
  author_name       text,
  author_avatar_url text,
  ameen_count       integer,
  has_ameened       boolean,
  created_at        timestamptz,
  seen              boolean
)
language plpgsql
stable
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
  v_user    uuid := auth.uid();
  v_langs   text[] := public.fn_dua_wall_languages(p_languages);
  v_limit   int := greatest(1, least(coalesce(p_limit, 20), 50));
  v_session timestamptz := least(coalesce(p_session_start, now()), now());
  v_count   int := 0;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if p_cursor_created_at is not null and p_cursor_id is null then raise exception 'invalid_cursor'; end if;

  -- Segment 1: unseen.
  if not coalesce(p_cursor_seen, false) then
    return query
      select p.id, p.body, p.language, p.is_anonymous,
             case when p.is_anonymous then null else pr.name end,
             case when p.is_anonymous then null else pr.avatar_url end,
             p.ameen_count,
             exists (select 1 from public.dua_wall_ameens a where a.dua_id = p.id and a.user_id = v_user),
             p.created_at,
             false
        from public.dua_wall_posts p
        join public.profiles pr on pr.id = p.author_id
       where p.status = 'published'
         and p.language = any (v_langs)
         and p.author_id <> v_user
         and not exists (select 1 from public.dua_wall_views v
                          where v.user_id = v_user and v.dua_id = p.id and v.seen_at < v_session)
         and not exists (select 1 from public.dua_wall_reports r
                          where r.dua_id = p.id and r.reporter_id = v_user)
         and (p_cursor_created_at is null or (p.created_at, p.id) < (p_cursor_created_at, p_cursor_id))
       order by p.created_at desc, p.id desc
       limit v_limit;
    get diagnostics v_count = row_count;
    if v_count >= v_limit then return; end if;
  end if;

  -- Segment 2: seen before this session. Starts from the top when we just
  -- finished segment 1; otherwise continues from the cursor.
  return query
    select p.id, p.body, p.language, p.is_anonymous,
           case when p.is_anonymous then null else pr.name end,
           case when p.is_anonymous then null else pr.avatar_url end,
           p.ameen_count,
           exists (select 1 from public.dua_wall_ameens a where a.dua_id = p.id and a.user_id = v_user),
           p.created_at,
           true
      from public.dua_wall_posts p
      join public.profiles pr on pr.id = p.author_id
      join public.dua_wall_views v on v.dua_id = p.id and v.user_id = v_user and v.seen_at < v_session
     where p.status = 'published'
       and p.language = any (v_langs)
       and p.author_id <> v_user
       and not exists (select 1 from public.dua_wall_reports r
                        where r.dua_id = p.id and r.reporter_id = v_user)
       and (not coalesce(p_cursor_seen, false)
            or p_cursor_created_at is null
            or (p.created_at, p.id) < (p_cursor_created_at, p_cursor_id))
     order by p.created_at desc, p.id desc
     limit v_limit - v_count;
end;
$$;
revoke all on function public.fn_dua_wall_feed(text[], timestamptz, boolean, timestamptz, uuid, integer) from public, anon;
grant execute on function public.fn_dua_wall_feed(text[], timestamptz, boolean, timestamptz, uuid, integer) to authenticated;

-- ---------------------------------------------------------------------------
-- Remember what the viewer has seen (first sighting wins). Batched, ≤ 100.
-- ---------------------------------------------------------------------------
create or replace function public.fn_dua_wall_mark_seen(p_ids uuid[])
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if p_ids is null or cardinality(p_ids) = 0 then return; end if;
  if cardinality(p_ids) > 100 then raise exception 'too_many_ids'; end if;

  insert into public.dua_wall_views (user_id, dua_id)
  select v_user, p.id
    from public.dua_wall_posts p
   where p.id = any (p_ids)
     and p.status = 'published'
  on conflict (user_id, dua_id) do nothing;
end;
$$;
revoke all on function public.fn_dua_wall_mark_seen(uuid[]) from public, anon;
grant execute on function public.fn_dua_wall_mark_seen(uuid[]) to authenticated;

-- ---------------------------------------------------------------------------
-- Say Ameen (free and Premium). Idempotent: one per user and dua (PK).
-- Notifies the author when they are Premium (pref `dua_ameen`). A pending
-- push for the same dua is not duplicated (collapse per dua).
-- ---------------------------------------------------------------------------
create or replace function public.fn_dua_wall_ameen(p_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user     uuid := auth.uid();
  v_author   uuid;
  v_inserted boolean := false;
  v_count    int;
  v_collapse text := 'dua_ameen_' || p_id::text;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;

  select author_id into v_author
    from public.dua_wall_posts
   where id = p_id and status = 'published'
   for update;
  if v_author is null then raise exception 'dua_not_found'; end if;
  if v_author = v_user then raise exception 'cannot_ameen_own_dua'; end if;

  insert into public.dua_wall_ameens (dua_id, user_id) values (p_id, v_user)
  on conflict (dua_id, user_id) do nothing;
  v_inserted := found;

  if v_inserted then
    update public.dua_wall_posts set ameen_count = ameen_count + 1
     where id = p_id
    returning ameen_count into v_count;

    if public.fn_is_premium(v_author)
       and not exists (select 1 from public.push_outbox o
                        where o.collapse_key = v_collapse and o.status = 'pending') then
      perform public.fn_push_enqueue(
        'dua_ameen', array[v_author], 'dua_ameen',
        jsonb_build_object('count', v_count),
        'https://nour-community.com/dua-wall/mine',
        v_collapse);
    end if;
  else
    select ameen_count into v_count from public.dua_wall_posts where id = p_id;
  end if;

  -- Saying Ameen also counts as seeing it.
  insert into public.dua_wall_views (user_id, dua_id) values (v_user, p_id)
  on conflict (user_id, dua_id) do nothing;

  return jsonb_build_object('ameen_count', v_count, 'has_ameened', true);
end;
$$;
revoke all on function public.fn_dua_wall_ameen(uuid) from public, anon;
grant execute on function public.fn_dua_wall_ameen(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Report (any user, once per dua). At the threshold (2) the dua goes
-- "under_review" and leaves the wall immediately.
-- ---------------------------------------------------------------------------
create or replace function public.fn_dua_wall_report(p_id uuid, p_reason text, p_details text default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user   uuid := auth.uid();
  v_author uuid;
  v_status public.dua_wall_status;
  v_count  int;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if p_reason is null or p_reason not in ('inappropriate','offensive','spam','other') then
    raise exception 'invalid_report_reason';
  end if;

  select author_id, status into v_author, v_status
    from public.dua_wall_posts where id = p_id
   for update;
  if v_author is null or v_status = 'removed' then raise exception 'dua_not_found'; end if;
  if v_author = v_user then raise exception 'cannot_report_own_dua'; end if;

  insert into public.dua_wall_reports (dua_id, reporter_id, reason, details)
  values (p_id, v_user, p_reason, nullif(left(btrim(coalesce(p_details, '')), 280), ''))
  on conflict (dua_id, reporter_id) do nothing;

  if found then
    update public.dua_wall_posts p
       set report_count = p.report_count + 1,
           status = case when p.status = 'published'
                          and p.report_count + 1 >= public.fn_dua_wall_report_threshold()
                         then 'under_review'::public.dua_wall_status else p.status end
     where p.id = p_id
    returning p.status, p.report_count into v_status, v_count;
  end if;

  return jsonb_build_object('reported', true);
end;
$$;
revoke all on function public.fn_dua_wall_report(uuid, text, text) from public, anon;
grant execute on function public.fn_dua_wall_report(uuid, text, text) to authenticated;

-- =============================================================================
-- 5. Admin RPCs (is_admin())
-- =============================================================================

-- Reported duas: text, author, number and reasons of reports.
-- p_status: 'under_review' (default), 'published' (reported but below the
-- threshold) or 'removed'.
create or replace function public.fn_admin_dua_wall_reports(
  p_status text default 'under_review',
  p_limit  integer default 50,
  p_offset integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_status public.dua_wall_status;
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not public.is_admin() then raise exception 'forbidden' using errcode = '42501'; end if;
  begin
    v_status := coalesce(p_status, 'under_review')::public.dua_wall_status;
  exception when invalid_text_representation then
    raise exception 'invalid_status';
  end;

  return coalesce((
    select jsonb_agg(row_json order by sort_at desc)
      from (
        select p.updated_at as sort_at,
               jsonb_build_object(
                 'id',            p.id,
                 'body',          p.body,
                 'language',      p.language,
                 'is_anonymous',  p.is_anonymous,
                 'status',        p.status,
                 'ameen_count',   p.ameen_count,
                 'report_count',  p.report_count,
                 'created_at',    p.created_at,
                 'author_id',     p.author_id,
                 'author_name',   pr.name,
                 'author_avatar_url', pr.avatar_url,
                 'reports', coalesce((
                    select jsonb_agg(jsonb_build_object(
                             'reason', r.reason, 'details', r.details,
                             'resolved', r.resolved, 'created_at', r.created_at)
                           order by r.created_at desc)
                      from public.dua_wall_reports r where r.dua_id = p.id), '[]'::jsonb)
               ) as row_json
          from public.dua_wall_posts p
          join public.profiles pr on pr.id = p.author_id
         where p.status = v_status
           and (v_status <> 'published' or p.report_count > 0)
         order by p.updated_at desc
         limit greatest(1, least(coalesce(p_limit, 50), 100))
        offset greatest(0, coalesce(p_offset, 0))
      ) t
  ), '[]'::jsonb);
end;
$$;
revoke all on function public.fn_admin_dua_wall_reports(text, integer, integer) from public, anon;
grant execute on function public.fn_admin_dua_wall_reports(text, integer, integer) to authenticated;

-- Restore (back on the wall, open reports resolved) or remove. Logged.
create or replace function public.fn_admin_dua_wall_decide(p_id uuid, p_action text, p_note text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_admin uuid := auth.uid();
  v_row   public.dua_wall_posts;
begin
  if v_admin is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not public.is_admin() then raise exception 'forbidden' using errcode = '42501'; end if;
  if p_action not in ('restore', 'remove') then raise exception 'invalid_action'; end if;

  select * into v_row from public.dua_wall_posts where id = p_id for update;
  if v_row.id is null then raise exception 'dua_not_found'; end if;

  insert into public.dua_wall_moderation_log (dua_id, admin_id, action, note, report_count, body_snapshot)
  values (p_id, v_admin, p_action, nullif(left(btrim(coalesce(p_note, '')), 500), ''), v_row.report_count, v_row.body);

  if p_action = 'restore' then
    update public.dua_wall_reports set resolved = true where dua_id = p_id and not resolved;
    update public.dua_wall_posts
       set status = 'published', report_count = 0, reviewed_at = now()
     where id = p_id;
  else
    update public.dua_wall_posts
       set status = 'removed', reviewed_at = now()
     where id = p_id;
  end if;
end;
$$;
revoke all on function public.fn_admin_dua_wall_decide(uuid, text, text) from public, anon;
grant execute on function public.fn_admin_dua_wall_decide(uuid, text, text) to authenticated;
