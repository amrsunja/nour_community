-- =============================================================================
-- Tasbih taps counted from the home-screen widget
-- Why: docs/HOME_PREMIUM_WIDGETS_IMPLEMENTATION.md §3.2. The app saves an
--      absolute count; the widget must send an increment, applied exactly once,
--      or a retry would award ajr twice and an old value would erase progress.
--
--   * widget_dhikr_batches: ids of the batches already applied.
--   * fn_widget_add_dhikr: applies one batch. The existing triggers keep doing
--     the rest: fn_dhikr_progress_guard (day window, daily cap) stays active,
--     fn_dhikr_progress_after_change awards ajr and marks the streak.
--
-- Not Premium-gated on purpose: tasbih is free in the app, and taps made before
-- Premium ended must not be lost.
-- Idempotent.
-- =============================================================================

create table if not exists public.widget_dhikr_batches (
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  batch_id   uuid        not null,
  created_at timestamptz not null default now(),
  primary key (user_id, batch_id)
);
create index if not exists widget_dhikr_batches_created_idx
  on public.widget_dhikr_batches(created_at);

-- No policy: only fn_widget_add_dhikr reads and writes it.
alter table public.widget_dhikr_batches enable row level security;
revoke all on table public.widget_dhikr_batches from anon, authenticated;

create or replace function public.fn_widget_add_dhikr(
  p_batch_id uuid,
  p_dhikr_id bigint,
  p_day      date,
  p_delta    integer
)
returns jsonb          -- {status: 'applied' | 'duplicate' | 'expired', current_count}
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user  uuid := auth.uid();
  v_today date;
  v_count integer;
  v_new   boolean;
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if p_batch_id is null or p_day is null then
    raise exception 'invalid_batch' using errcode = '22023';
  end if;
  -- Far above what a day of tapping reaches; the daily cap is applied by the guard.
  if p_delta is null or p_delta < 1 or p_delta > 10000 then
    raise exception 'invalid_delta' using errcode = '22023';
  end if;
  if not exists (select 1 from public.dhikrs where id = p_dhikr_id and is_active) then
    raise exception 'not_found' using errcode = 'P0002';
  end if;

  -- Same window as fn_dhikr_progress_guard, but a status instead of an error:
  -- the app then drops the batch.
  v_today := public.fn_local_date(v_user);
  if p_day < v_today - 1 or p_day > v_today + 1 then
    return jsonb_build_object('status', 'expired', 'current_count', null);
  end if;

  -- A concurrent call with the same id waits here, then finds the row.
  insert into public.widget_dhikr_batches (user_id, batch_id)
  values (v_user, p_batch_id)
  on conflict (user_id, batch_id) do nothing;
  v_new := found;

  if v_new then
    insert into public.dhikr_progress as dp (user_id, dhikr_id, current_count, progress_date)
    values (v_user, p_dhikr_id, p_delta, p_day)
    on conflict (user_id, dhikr_id, progress_date)
    do update set current_count = dp.current_count + excluded.current_count
    returning dp.current_count into v_count;
  else
    select current_count into v_count
      from public.dhikr_progress
     where user_id = v_user and dhikr_id = p_dhikr_id and progress_date = p_day;
  end if;

  return jsonb_build_object(
    'status', case when v_new then 'applied' else 'duplicate' end,
    'current_count', coalesce(v_count, 0));
end;
$$;
revoke all on function public.fn_widget_add_dhikr(uuid, bigint, date, integer) from public, anon;
grant execute on function public.fn_widget_add_dhikr(uuid, bigint, date, integer) to authenticated;

-- -----------------------------------------------------------------------------
-- Cleanup. A batch is refused after about a day (expired), so an id older than
-- 30 days can't be replayed.
-- -----------------------------------------------------------------------------
do $$
begin
  begin
    create extension if not exists pg_cron;
  exception when others then
    raise notice 'pg_cron not available (%): schedule widget-dhikr-batches-cleanup manually.', sqlerrm;
  end;

  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'widget-dhikr-batches-cleanup';
    perform cron.schedule(
      'widget-dhikr-batches-cleanup',
      '53 3 * * *',
      $job$delete from public.widget_dhikr_batches where created_at < now() - interval '30 days'$job$
    );
  end if;
end $$;
