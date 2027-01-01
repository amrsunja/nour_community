-- =============================================================================
-- Quiz History (Quiz Histoire)
-- Why: signed quote Devis AD202610-13 (docs/devis_v2_quiz_histoire_fr.md)
--      + docs/v2_premium/02_SECURITY_RULES.md.
--
-- A brand-new game mode, fully separate from the daily quiz: nothing here
-- touches quiz_questions / quiz_plays / getQuiz / submitQuiz, so old app
-- versions keep working unchanged.
--
--   * Content: universe -> chapters (one per prophet) -> levels (9 per chapter)
--     -> questions (8-10 per level). Titles and texts are jsonb maps
--     {"en": "...", "fr": "...", ...}; the app falls back to "en".
--     Each chapter carries a `map` jsonb scene (keywords of native painters,
--     see docs/quiz_history/MAP_FORMAT.md). Content is loaded with
--     backend/supabase/tools/quiz_history_import.py, never by the app.
--   * Progression (§2.1): a level is passed when the ajr earned in the attempt
--     reaches its pass_ajr (default: 60% of the level's ajr). Stars: 1 passed,
--     2 >= 80% of the ajr, 3 all answers right. The next level unlocks once
--     the previous one is passed. Leaving mid-level keeps the attempt, which
--     resumes at the next unanswered question without costing energy.
--   * Ajr: only improvements over the user's best score in a level are
--     credited (replaying can't farm ajr). Credited to ajr_log with
--     source 'quiz_history', so it counts in the global ajr, the family
--     leaderboard and the streak (quick action).
--   * Free / Premium (§2.4): the first `quiz_history_free_levels` levels are
--     free. After them, levels need fn_is_premium (hard gate on start).
--   * Energy (§2.5): max `quiz_history_energy_max`, +1 every
--     `quiz_history_energy_refill_minutes`, computed lazily from server time
--     (the phone clock is never used). Every new attempt costs the level's
--     energy_cost (Premium included).
--   * Answers are checked on the server one by one; the correct option of a
--     question is only returned after it has been answered.
--
-- Every table is RLS-on with NO client policy: all access goes through the
-- SECURITY DEFINER functions below.
-- =============================================================================

-- =============================================================================
-- 1. Config (kill switch + tunables, readable by the app through app_config)
-- =============================================================================
insert into public.app_config (key, value) values
  ('quiz_history_enabled',               'true'::jsonb),
  ('quiz_history_free_levels',           '3'::jsonb),
  ('quiz_history_preview_levels',        '3'::jsonb),   -- greyed levels shown to free users after the free ones
  ('quiz_history_reveal_ahead',          '3'::jsonb),   -- levels visible (no clouds) from the current one
  ('quiz_history_pass_percent',          '60'::jsonb),  -- default pass score when a level has no pass_ajr
  ('quiz_history_energy_max',            '3'::jsonb),
  ('quiz_history_energy_refill_minutes', '120'::jsonb)
on conflict (key) do nothing;

-- =============================================================================
-- 2. Content tables
-- =============================================================================
create table if not exists public.qh_universes (
  id          text primary key check (id ~ '^[a-z0-9_]{2,40}$'),
  sort_order  integer not null default 0,
  title       jsonb not null check (jsonb_typeof(title) = 'object' and title ? 'en'),
  subtitle    jsonb not null default '{}'::jsonb check (jsonb_typeof(subtitle) = 'object'),
  theme       jsonb not null default '{}'::jsonb check (jsonb_typeof(theme) = 'object'),  -- universe card look
  map         jsonb not null default '{}'::jsonb check (jsonb_typeof(map) = 'object'),    -- universe-wide layers (sky cap…)
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table if not exists public.qh_chapters (
  id           bigint generated always as identity primary key,
  universe_id  text not null references public.qh_universes(id) on delete cascade,
  number       integer not null check (number between 1 and 999),
  title        jsonb not null check (jsonb_typeof(title) = 'object' and title ? 'en'),
  subtitle     jsonb not null default '{}'::jsonb check (jsonb_typeof(subtitle) = 'object'),
  map          jsonb not null default '{}'::jsonb check (jsonb_typeof(map) = 'object'),
  is_active    boolean not null default true,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (universe_id, number)
);

create table if not exists public.qh_levels (
  id           bigint generated always as identity primary key,
  chapter_id   bigint not null references public.qh_chapters(id) on delete cascade,
  number       integer not null check (number between 1 and 99),
  title        jsonb not null check (jsonb_typeof(title) = 'object' and title ? 'en'),
  pass_ajr     integer check (pass_ajr is null or pass_ajr >= 0),   -- null = quiz_history_pass_percent of the level's ajr
  energy_cost  integer not null default 1 check (energy_cost between 0 and 10),
  is_active    boolean not null default true,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (chapter_id, number)
);

create table if not exists public.qh_questions (
  id              bigint generated always as identity primary key,
  level_id        bigint not null references public.qh_levels(id) on delete cascade,
  position        integer not null check (position between 1 and 99),
  prompt          jsonb not null check (jsonb_typeof(prompt) = 'object' and prompt ? 'en'),   -- "What does"
  prompt_after    jsonb check (prompt_after is null or jsonb_typeof(prompt_after) = 'object'), -- "mean" (after the arabic)
  arabic_text     text,
  transliteration text,
  audio_url       text check (audio_url is null or audio_url ~ '^https://'),
  -- [{"en": "...", "fr": "..."}, ...] 2 to 4 options, in display order (A, B, C, D)
  options         jsonb not null check (jsonb_typeof(options) = 'array' and jsonb_array_length(options) between 2 and 4),
  correct_option  smallint not null check (correct_option between 1 and 4),   -- 1-based, like quiz_questions
  explanation     jsonb check (explanation is null or jsonb_typeof(explanation) = 'object'),
  ajr             smallint not null default 5 check (ajr between 1 and 100),
  is_active       boolean not null default true,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  unique (level_id, position),
  check (correct_option <= jsonb_array_length(options))
);

create index if not exists qh_chapters_universe_idx on public.qh_chapters (universe_id, number);
create index if not exists qh_levels_chapter_idx    on public.qh_levels (chapter_id, number);
create index if not exists qh_questions_level_idx   on public.qh_questions (level_id, position) where is_active;

-- =============================================================================
-- 3. Per-user tables
-- =============================================================================
create table if not exists public.qh_attempts (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references public.profiles(id) on delete cascade,
  level_id       bigint not null references public.qh_levels(id) on delete cascade,
  status         text not null default 'in_progress'
                   check (status in ('in_progress', 'passed', 'failed', 'abandoned')),
  question_ids   bigint[] not null check (cardinality(question_ids) between 1 and 99),  -- frozen at start
  answers        smallint[] not null default '{}',   -- chosen option (1-based) per answered question, in order
  correct_count  integer not null default 0,
  earned_ajr     integer not null default 0,
  max_ajr        integer not null default 0,
  stars          smallint not null default 0 check (stars between 0 and 3),
  awarded_ajr    integer not null default 0,         -- what was really credited to ajr_log
  started_at     timestamptz not null default now(),
  finished_at    timestamptz,
  updated_at     timestamptz not null default now(),
  check (cardinality(answers) <= cardinality(question_ids))
);

-- One running attempt per user and level (resume instead of a new one).
create unique index if not exists qh_attempts_one_running_idx
  on public.qh_attempts (user_id, level_id) where status = 'in_progress';
create index if not exists qh_attempts_user_idx on public.qh_attempts (user_id, started_at desc);

create table if not exists public.qh_level_progress (
  user_id     uuid not null references public.profiles(id) on delete cascade,
  level_id    bigint not null references public.qh_levels(id) on delete cascade,
  best_stars  smallint not null default 0 check (best_stars between 0 and 3),
  best_ajr    integer not null default 0,
  plays       integer not null default 0,
  passed_at   timestamptz,
  updated_at  timestamptz not null default now(),
  primary key (user_id, level_id)
);

-- Energy is stored as (value at anchor_at); the current value is computed from
-- now() on every read (02 §R2.8: time-based state is evaluated at read time).
create table if not exists public.qh_energy (
  user_id     uuid primary key references public.profiles(id) on delete cascade,
  energy      integer not null check (energy >= 0),
  anchor_at   timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- updated_at triggers
do $$
declare t text;
begin
  foreach t in array array['qh_universes','qh_chapters','qh_levels','qh_questions','qh_attempts','qh_level_progress','qh_energy'] loop
    execute format('drop trigger if exists trg_%1$s_updated_at on public.%1$s', t);
    execute format('create trigger trg_%1$s_updated_at before update on public.%1$s
                    for each row execute function public.set_updated_at()', t);
  end loop;
end $$;

-- =============================================================================
-- 4. RLS: on, no client policy. Everything goes through the RPCs below.
-- =============================================================================
alter table public.qh_universes      enable row level security;
alter table public.qh_chapters       enable row level security;
alter table public.qh_levels         enable row level security;
alter table public.qh_questions      enable row level security;
alter table public.qh_attempts       enable row level security;
alter table public.qh_level_progress enable row level security;
alter table public.qh_energy         enable row level security;

revoke all on table public.qh_universes      from anon, authenticated;
revoke all on table public.qh_chapters       from anon, authenticated;
revoke all on table public.qh_levels         from anon, authenticated;
revoke all on table public.qh_questions      from anon, authenticated;
revoke all on table public.qh_attempts       from anon, authenticated;
revoke all on table public.qh_level_progress from anon, authenticated;
revoke all on table public.qh_energy         from anon, authenticated;

-- =============================================================================
-- 5. Internal helpers (not callable by clients)
-- =============================================================================
create or replace function public.fn_qh_cfg_int(p_key text, p_default integer)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select (c.value #>> '{}')::integer from public.app_config c where c.key = p_key), p_default);
$$;
revoke all on function public.fn_qh_cfg_int(text, integer) from public, anon, authenticated;

create or replace function public.fn_qh_enabled()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select (c.value #>> '{}')::boolean from public.app_config c where c.key = 'quiz_history_enabled'), true);
$$;
revoke all on function public.fn_qh_enabled() from public, anon, authenticated;

create or replace function public.fn_qh_pass_ajr(p_pass_ajr integer, p_max_ajr integer)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select least(
    coalesce(p_max_ajr, 0),
    coalesce(p_pass_ajr, ceil(coalesce(p_max_ajr, 0) * public.fn_qh_cfg_int('quiz_history_pass_percent', 60) / 100.0)::integer)
  );
$$;
revoke all on function public.fn_qh_pass_ajr(integer, integer) from public, anon, authenticated;

-- Playable levels of a universe in play order (levels without any active
-- question are skipped, so content can be loaded progressively).
create or replace function public.fn_qh_level_order(p_universe text)
returns table (level_id bigint, chapter_id bigint, chapter_number integer, level_number integer, global_index integer)
language sql
stable
security definer
set search_path = public
as $$
  select l.id, c.id, c.number, l.number,
         (row_number() over (order by c.number, l.number))::integer
    from public.qh_levels l
    join public.qh_chapters c on c.id = l.chapter_id
    join public.qh_universes u on u.id = c.universe_id
   where c.universe_id = p_universe
     and u.is_active and c.is_active and l.is_active
     and exists (select 1 from public.qh_questions q where q.level_id = l.id and q.is_active);
$$;
revoke all on function public.fn_qh_level_order(text) from public, anon, authenticated;

-- Global index of the first level the user has not passed yet (total + 1 when
-- everything is passed).
create or replace function public.fn_qh_frontier(p_user uuid, p_universe text)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select min(lo.global_index)
       from public.fn_qh_level_order(p_universe) lo
       left join public.qh_level_progress p on p.level_id = lo.level_id and p.user_id = p_user
      where p.passed_at is null),
    (select count(*)::integer from public.fn_qh_level_order(p_universe)) + 1
  );
$$;
revoke all on function public.fn_qh_frontier(uuid, text) from public, anon, authenticated;

-- Reads (and optionally spends) the user's energy. Locks the energy row, so
-- concurrent starts of the same user are serialized. Raises 'qh_no_energy'.
create or replace function public.fn_qh_energy_apply(p_user uuid, p_consume integer default 0)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_max     integer := greatest(1, public.fn_qh_cfg_int('quiz_history_energy_max', 3));
  v_minutes integer := greatest(1, public.fn_qh_cfg_int('quiz_history_energy_refill_minutes', 120));
  v_period  interval;
  v_energy  integer;
  v_anchor  timestamptz;
  v_steps   integer;
begin
  v_period := make_interval(mins => v_minutes);

  insert into public.qh_energy (user_id, energy, anchor_at)
  values (p_user, v_max, now())
  on conflict (user_id) do nothing;

  select e.energy, e.anchor_at into v_energy, v_anchor
    from public.qh_energy e where e.user_id = p_user for update;

  if v_energy >= v_max then
    v_energy := v_max;
    v_anchor := now();                                   -- full: the refill clock doesn't run
  else
    v_steps := floor(extract(epoch from (now() - v_anchor)) / extract(epoch from v_period))::integer;
    if v_steps > 0 then
      v_energy := least(v_max, v_energy + v_steps);
      v_anchor := case when v_energy >= v_max then now() else v_anchor + v_period * v_steps end;
    end if;
  end if;

  if coalesce(p_consume, 0) > 0 then
    if v_energy < p_consume then raise exception 'qh_no_energy'; end if;
    if v_energy >= v_max then v_anchor := now(); end if; -- first spend from full starts the clock
    v_energy := v_energy - p_consume;
  end if;

  update public.qh_energy set energy = v_energy, anchor_at = v_anchor where user_id = p_user;

  return jsonb_build_object(
    'energy', v_energy,
    'max', v_max,
    'refill_seconds', v_minutes * 60,
    'seconds_to_next', case when v_energy < v_max
      then greatest(0, ceil(extract(epoch from (v_anchor + v_period - now()))))::integer end,
    'server_now', now()
  );
end;
$$;
revoke all on function public.fn_qh_energy_apply(uuid, integer) from public, anon, authenticated;

-- Client view of an attempt. The correct option of a question is only included
-- once the question has been answered.
create or replace function public.fn_qh_attempt_json(p_attempt public.qh_attempts)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'attempt_id',    p_attempt.id,
    'level_id',      p_attempt.level_id,
    'status',        p_attempt.status,
    'total',         cardinality(p_attempt.question_ids),
    'answered',      cardinality(p_attempt.answers),
    'correct_count', p_attempt.correct_count,
    'earned_ajr',    p_attempt.earned_ajr,
    'max_ajr',       p_attempt.max_ajr,
    'questions', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id',              q.id,
               'prompt',          q.prompt,
               'prompt_after',    q.prompt_after,
               'arabic_text',     q.arabic_text,
               'transliteration', q.transliteration,
               'audio_url',       q.audio_url,
               'options',         q.options,
               'ajr',             q.ajr,
               'answer', case when t.ord <= cardinality(p_attempt.answers) then jsonb_build_object(
                   'selected',       p_attempt.answers[t.ord],
                   'correct_option', q.correct_option,
                   'correct',        p_attempt.answers[t.ord] = q.correct_option,
                   'explanation',    q.explanation)
                 end
             ) order by t.ord)
        from unnest(p_attempt.question_ids) with ordinality as t(qid, ord)
        join public.qh_questions q on q.id = t.qid
    ), '[]'::jsonb)
  );
$$;
revoke all on function public.fn_qh_attempt_json(public.qh_attempts) from public, anon, authenticated;

-- =============================================================================
-- 6. Client RPCs
-- =============================================================================

-- 6.1 Universes list with the caller's progress.
create or replace function public.fn_qh_universes()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not public.fn_qh_enabled() then raise exception 'qh_disabled'; end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id',            u.id,
             'title',         u.title,
             'subtitle',      u.subtitle,
             'theme',         u.theme,
             'chapter_count', (select count(distinct lo.chapter_id) from public.fn_qh_level_order(u.id) lo),
             'level_count',   (select count(*) from public.fn_qh_level_order(u.id) lo),
             'levels_passed', (select count(*) from public.fn_qh_level_order(u.id) lo
                                 join public.qh_level_progress p on p.level_id = lo.level_id
                                where p.user_id = v_user and p.passed_at is not null),
             'stars',         (select coalesce(sum(p.best_stars), 0) from public.fn_qh_level_order(u.id) lo
                                 join public.qh_level_progress p on p.level_id = lo.level_id
                                where p.user_id = v_user)
           ) order by u.sort_order, u.id)
      from public.qh_universes u
     where u.is_active
  ), '[]'::jsonb);
end;
$$;
revoke all on function public.fn_qh_universes() from public, anon;
grant execute on function public.fn_qh_universes() to authenticated;

-- 6.2 Full map of a universe: chapters (with their scene), levels with the
--     caller's state, reveal limit for the clouds, energy.
--     Level states: completed | current | available | locked | premium.
create or replace function public.fn_qh_map(p_universe text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user     uuid := auth.uid();
  v_universe public.qh_universes;
  v_premium  boolean;
  v_free     integer;
  v_preview  integer;
  v_ahead    integer;
  v_total    integer;
  v_frontier integer;
  v_reveal   integer;
  v_chapters jsonb;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not public.fn_qh_enabled() then raise exception 'qh_disabled'; end if;

  select * into v_universe from public.qh_universes u where u.id = p_universe and u.is_active;
  if not found then raise exception 'qh_universe_not_found'; end if;

  v_premium  := public.fn_is_premium(v_user);
  v_free     := greatest(0, public.fn_qh_cfg_int('quiz_history_free_levels', 3));
  v_preview  := greatest(0, public.fn_qh_cfg_int('quiz_history_preview_levels', 3));
  v_ahead    := greatest(1, public.fn_qh_cfg_int('quiz_history_reveal_ahead', 3));
  select count(*)::integer into v_total from public.fn_qh_level_order(p_universe);
  v_frontier := public.fn_qh_frontier(v_user, p_universe);
  v_reveal   := least(v_total, greatest(v_free + v_preview, v_frontier + v_ahead - 1));

  with lo as (
    select * from public.fn_qh_level_order(p_universe)
  ), stats as (
    select q.level_id, count(*)::integer as qc, sum(q.ajr)::integer as max_ajr
      from public.qh_questions q
     where q.is_active and q.level_id in (select level_id from lo)
     group by q.level_id
  ), running as (
    select distinct on (a.level_id) a.id, a.level_id,
           cardinality(a.answers) as answered, cardinality(a.question_ids) as total,
           a.earned_ajr, a.max_ajr
      from public.qh_attempts a
     where a.user_id = v_user and a.status = 'in_progress'
     order by a.level_id, a.started_at desc
  ), lv as (
    select lo.chapter_id, lo.global_index, jsonb_build_object(
             'id',             l.id,
             'number',         l.number,
             'global_index',   lo.global_index,
             'title',          l.title,
             'question_count', coalesce(s.qc, 0),
             'max_ajr',        coalesce(s.max_ajr, 0),
             'pass_ajr',       public.fn_qh_pass_ajr(l.pass_ajr, coalesce(s.max_ajr, 0)),
             'energy_cost',    l.energy_cost,
             'best_stars',     coalesce(p.best_stars, 0),
             'best_ajr',       coalesce(p.best_ajr, 0),
             'passed',         p.passed_at is not null,
             'attempt', case when r.id is null then null else jsonb_build_object(
                 'id', r.id, 'answered', r.answered, 'total', r.total,
                 'earned_ajr', r.earned_ajr, 'max_ajr', r.max_ajr) end,
             'state', case
                 when lo.global_index > v_free and not v_premium then 'premium'
                 when p.passed_at is not null then 'completed'
                 when lo.global_index = v_frontier then 'current'
                 when lo.global_index < v_frontier then 'available'
                 else 'locked' end
           ) as j
      from lo
      join public.qh_levels l on l.id = lo.level_id
      left join stats s on s.level_id = l.id
      left join public.qh_level_progress p on p.level_id = l.id and p.user_id = v_user
      left join running r on r.level_id = l.id
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'id',       c.id,
           'number',   c.number,
           'title',    c.title,
           'subtitle', c.subtitle,
           'map',      c.map,
           'levels',   coalesce((select jsonb_agg(lv.j order by lv.global_index) from lv where lv.chapter_id = c.id), '[]'::jsonb)
         ) order by c.number), '[]'::jsonb)
    into v_chapters
    from public.qh_chapters c
   where c.universe_id = p_universe and c.is_active
     and exists (select 1 from lo where lo.chapter_id = c.id);

  return jsonb_build_object(
    'universe', jsonb_build_object(
      'id', v_universe.id, 'title', v_universe.title, 'subtitle', v_universe.subtitle,
      'theme', v_universe.theme, 'map', v_universe.map),
    'is_premium',     v_premium,
    'free_levels',    v_free,
    'preview_levels', v_preview,
    'total_levels',   v_total,
    'frontier',       v_frontier,
    'reveal_until',   v_reveal,
    'energy',         public.fn_qh_energy_apply(v_user, 0),
    'chapters',       v_chapters
  );
end;
$$;
revoke all on function public.fn_qh_map(text) from public, anon;
grant execute on function public.fn_qh_map(text) to authenticated;

-- 6.3 Energy only (refresh after the countdown, header).
create or replace function public.fn_qh_energy()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  return public.fn_qh_energy_apply(v_user, 0);
end;
$$;
revoke all on function public.fn_qh_energy() from public, anon;
grant execute on function public.fn_qh_energy() to authenticated;

-- 6.4 Start (or resume) a level. A new attempt costs energy; resuming doesn't.
create or replace function public.fn_qh_start_level(p_level_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user     uuid := auth.uid();
  v_level    record;
  v_index    integer;
  v_free     integer;
  v_energy   jsonb;
  v_attempt  public.qh_attempts;
  v_ids      bigint[];
  v_max_ajr  integer;
  v_resumed  boolean := false;
  v_charge   boolean := true;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not public.fn_qh_enabled() then raise exception 'qh_disabled'; end if;

  select l.id, l.number, l.title, l.pass_ajr, l.energy_cost,
         c.id as chapter_id, c.number as chapter_number, c.title as chapter_title, c.universe_id
    into v_level
    from public.qh_levels l
    join public.qh_chapters c on c.id = l.chapter_id
    join public.qh_universes u on u.id = c.universe_id
   where l.id = p_level_id and l.is_active and c.is_active and u.is_active;
  if not found then raise exception 'qh_level_not_found'; end if;

  select lo.global_index into v_index
    from public.fn_qh_level_order(v_level.universe_id) lo where lo.level_id = p_level_id;
  if v_index is null then raise exception 'qh_level_not_found'; end if;

  -- Sequential unlock: only passed levels and the frontier can be played.
  if v_index > public.fn_qh_frontier(v_user, v_level.universe_id) then
    raise exception 'qh_level_locked';
  end if;

  -- Premium hard gate (02 §1: the phone never decides access).
  v_free := greatest(0, public.fn_qh_cfg_int('quiz_history_free_levels', 3));
  if v_index > v_free and not public.fn_is_premium(v_user) then
    raise exception 'premium_required';
  end if;

  -- Locks the energy row: serializes concurrent starts of this user.
  v_energy := public.fn_qh_energy_apply(v_user, 0);

  select * into v_attempt
    from public.qh_attempts a
   where a.user_id = v_user and a.level_id = p_level_id and a.status = 'in_progress'
   for update;

  if found then
    -- Resume, unless the level's questions were deleted since (content edit):
    -- then the old attempt is dropped and a new one starts for free.
    if (select count(*) from public.qh_questions q where q.id = any (v_attempt.question_ids))
       = cardinality(v_attempt.question_ids) then
      v_resumed := true;
    else
      update public.qh_attempts set status = 'abandoned', finished_at = now() where id = v_attempt.id;
      v_charge := false;
    end if;
  end if;

  if not v_resumed then
    select array_agg(q.id order by q.position), coalesce(sum(q.ajr), 0)::integer
      into v_ids, v_max_ajr
      from public.qh_questions q
     where q.level_id = p_level_id and q.is_active;
    if v_ids is null then raise exception 'qh_level_empty'; end if;

    if v_charge then
      v_energy := public.fn_qh_energy_apply(v_user, v_level.energy_cost);  -- raises qh_no_energy
    end if;

    insert into public.qh_attempts (user_id, level_id, question_ids, max_ajr)
    values (v_user, p_level_id, v_ids, v_max_ajr)
    returning * into v_attempt;
  end if;

  return public.fn_qh_attempt_json(v_attempt) || jsonb_build_object(
    'resumed', v_resumed,
    'energy',  v_energy,
    'level', jsonb_build_object(
      'id',             v_level.id,
      'number',         v_level.number,
      'title',          v_level.title,
      'chapter_id',     v_level.chapter_id,
      'chapter_number', v_level.chapter_number,
      'chapter_title',  v_level.chapter_title,
      'global_index',   v_index,
      'energy_cost',    v_level.energy_cost,
      'pass_ajr',       public.fn_qh_pass_ajr(v_level.pass_ajr, v_attempt.max_ajr))
  );
end;
$$;
revoke all on function public.fn_qh_start_level(bigint) from public, anon;
grant execute on function public.fn_qh_start_level(bigint) to authenticated;

-- 6.5 Answer the next question of a running attempt. Idempotent: answering an
--     already answered question returns the stored result.
create or replace function public.fn_qh_answer(p_attempt_id uuid, p_question_id bigint, p_option integer)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user     uuid := auth.uid();
  v_attempt  public.qh_attempts;
  v_question public.qh_questions;
  v_answered integer;
  v_idx      integer;
  v_selected integer;
  v_correct  boolean;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;

  select * into v_attempt from public.qh_attempts a
   where a.id = p_attempt_id and a.user_id = v_user
   for update;
  if not found then raise exception 'qh_attempt_not_found'; end if;

  v_answered := cardinality(v_attempt.answers);
  v_idx := array_position(v_attempt.question_ids, p_question_id);
  if v_idx is null then raise exception 'qh_invalid_answer'; end if;

  select * into v_question from public.qh_questions q where q.id = p_question_id;
  if not found then raise exception 'qh_invalid_answer'; end if;

  if v_idx <= v_answered then
    v_selected := v_attempt.answers[v_idx];          -- replay of a stored answer
  else
    if v_attempt.status <> 'in_progress' then raise exception 'qh_attempt_closed'; end if;
    if v_idx <> v_answered + 1 then raise exception 'qh_invalid_answer'; end if;   -- answer in order only
    if p_option is null or p_option < 1 or p_option > jsonb_array_length(v_question.options) then
      raise exception 'qh_invalid_answer';
    end if;
    v_selected := p_option;
    v_correct := v_selected = v_question.correct_option;

    update public.qh_attempts
       set answers       = answers || v_selected::smallint,
           correct_count = correct_count + case when v_correct then 1 else 0 end,
           earned_ajr    = earned_ajr + case when v_correct then v_question.ajr else 0 end
     where id = v_attempt.id
    returning * into v_attempt;
    v_answered := cardinality(v_attempt.answers);
  end if;

  v_correct := v_selected = v_question.correct_option;
  return jsonb_build_object(
    'question_id',    v_question.id,
    'selected',       v_selected,
    'correct_option', v_question.correct_option,
    'correct',        v_correct,
    'ajr',            case when v_correct then v_question.ajr else 0 end,
    'explanation',    v_question.explanation,
    'answered',       v_answered,
    'total',          cardinality(v_attempt.question_ids),
    'correct_count',  v_attempt.correct_count,
    'earned_ajr',     v_attempt.earned_ajr,
    'is_last',        v_answered >= cardinality(v_attempt.question_ids)
  );
end;
$$;
revoke all on function public.fn_qh_answer(uuid, bigint, integer) from public, anon;
grant execute on function public.fn_qh_answer(uuid, bigint, integer) to authenticated;

-- 6.6 Finish an attempt: score, stars, ajr (improvement only), progress,
--     streak. Idempotent: finishing twice returns the same result.
create or replace function public.fn_qh_finish(p_attempt_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user       uuid := auth.uid();
  v_attempt    public.qh_attempts;
  v_level      record;
  v_index      integer;
  v_total      integer;
  v_pass       integer;
  v_passed     boolean;
  v_stars      integer;
  v_prev       public.qh_level_progress;
  v_award      integer := 0;
  v_newly      boolean := false;
  v_day        date;
  v_next       record;
  v_free       integer;
  v_premium    boolean;
  v_chapter_done boolean := false;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;

  select * into v_attempt from public.qh_attempts a
   where a.id = p_attempt_id and a.user_id = v_user
   for update;
  if not found then raise exception 'qh_attempt_not_found'; end if;
  if v_attempt.status = 'abandoned' then raise exception 'qh_attempt_closed'; end if;

  select l.id, l.number, l.pass_ajr, c.id as chapter_id, c.universe_id
    into v_level
    from public.qh_levels l join public.qh_chapters c on c.id = l.chapter_id
   where l.id = v_attempt.level_id;

  v_total  := cardinality(v_attempt.question_ids);
  v_pass   := public.fn_qh_pass_ajr(v_level.pass_ajr, v_attempt.max_ajr);
  v_passed := v_attempt.earned_ajr >= v_pass;

  if v_attempt.status = 'in_progress' then
    if cardinality(v_attempt.answers) < v_total then raise exception 'qh_attempt_incomplete'; end if;

    v_stars := case
      when not v_passed then 0
      when v_attempt.correct_count >= v_total then 3
      when v_attempt.earned_ajr >= ceil(v_attempt.max_ajr * 0.8) then 2
      else 1 end;

    select * into v_prev from public.qh_level_progress p
     where p.user_id = v_user and p.level_id = v_level.id
     for update;

    v_award := greatest(0, v_attempt.earned_ajr - coalesce(v_prev.best_ajr, 0));
    v_newly := v_passed and v_prev.passed_at is null;
    v_day   := public.fn_local_date(v_user);

    if v_award > 0 then
      insert into public.ajr_log (user_id, earned_ajr, source, source_id, earned_on)
      values (v_user, v_award, 'quiz_history', v_level.id, v_day);
    end if;
    perform public.fn_mark_daily_activity(v_user, 'quick_action', v_day);

    insert into public.qh_level_progress as p (user_id, level_id, best_stars, best_ajr, plays, passed_at)
    values (v_user, v_level.id, v_stars, v_attempt.earned_ajr, 1, case when v_passed then now() end)
    on conflict (user_id, level_id) do update
       set best_stars = greatest(p.best_stars, excluded.best_stars),
           best_ajr   = greatest(p.best_ajr, excluded.best_ajr),
           plays      = p.plays + 1,
           passed_at  = coalesce(p.passed_at, excluded.passed_at);

    update public.qh_attempts
       set status = case when v_passed then 'passed' else 'failed' end,
           stars = v_stars, awarded_ajr = v_award, finished_at = now()
     where id = v_attempt.id
    returning * into v_attempt;

    if v_newly then
      v_chapter_done := not exists (
        select 1 from public.fn_qh_level_order(v_level.universe_id) lo
          left join public.qh_level_progress p on p.level_id = lo.level_id and p.user_id = v_user
         where lo.chapter_id = v_level.chapter_id and p.passed_at is null);
    end if;
  end if;

  select lo.global_index into v_index
    from public.fn_qh_level_order(v_level.universe_id) lo where lo.level_id = v_level.id;
  select lo.level_id, lo.global_index into v_next
    from public.fn_qh_level_order(v_level.universe_id) lo where lo.global_index = v_index + 1;
  v_free    := greatest(0, public.fn_qh_cfg_int('quiz_history_free_levels', 3));
  v_premium := public.fn_is_premium(v_user);

  return jsonb_build_object(
    'attempt_id',        v_attempt.id,
    'level_id',          v_level.id,
    'passed',            v_attempt.status = 'passed',
    'stars',             v_attempt.stars,
    'correct_count',     v_attempt.correct_count,
    'total',             v_total,
    'earned_ajr',        v_attempt.earned_ajr,
    'awarded_ajr',       v_attempt.awarded_ajr,
    'max_ajr',           v_attempt.max_ajr,
    'pass_ajr',          v_pass,
    'newly_passed',      v_newly,
    'chapter_completed', v_chapter_done,
    'next_level', case when v_next.level_id is null then null else jsonb_build_object(
        'id', v_next.level_id,
        'requires_premium', v_next.global_index > v_free and not v_premium) end,
    'energy', public.fn_qh_energy_apply(v_user, 0)
  );
end;
$$;
revoke all on function public.fn_qh_finish(uuid) from public, anon;
grant execute on function public.fn_qh_finish(uuid) to authenticated;
