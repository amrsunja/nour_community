-- =============================================================================
-- Push outbox — transactional pushes written from SQL, sent by an edge
-- dispatcher (`process-push-outbox`).
-- Why: docs/v2_premium/05_FAMILY_PACK.md §10. Family events happen inside SQL
--      (join RPCs, ajr triggers, account deletion); writing an outbox row in
--      the same transaction keeps them atomic.
--
-- Service role only (RLS on, no policies). The dispatcher is triggered every
-- minute by pg_cron + pg_net with secrets read from Vault (created manually,
-- never in a migration — see backend/SETUP.md "Premium & Family").
-- =============================================================================

create table if not exists public.push_outbox (
  id           bigserial primary key,
  kind         public.push_kind not null,
  user_ids     uuid[] not null,
  template     text not null,                         -- e.g. 'family_member_joined'
  params       jsonb not null default '{}'::jsonb,    -- {name:'Karim'} / {kind:'family_dhikr', pct:50}
  link         text,                                  -- 'https://nour-community.com/family'
  collapse_key text,
  status       text not null default 'pending'
               check (status in ('pending','sending','sent','failed')),
  attempts     int not null default 0,
  claimed_at   timestamptz,
  last_error   text,
  created_at   timestamptz not null default now(),
  sent_at      timestamptz
);
create index if not exists push_outbox_pending_idx
  on public.push_outbox(created_at) where status in ('pending','sending');

alter table public.push_outbox enable row level security;
revoke all on table public.push_outbox from anon, authenticated;
revoke all on sequence public.push_outbox_id_seq from anon, authenticated;

-- -----------------------------------------------------------------------------
-- Internal enqueue helper (used by family RPCs / triggers). Never client-callable.
-- Empty recipient lists are dropped silently.
-- -----------------------------------------------------------------------------
create or replace function public.fn_push_enqueue(
  p_kind        public.push_kind,
  p_user_ids    uuid[],
  p_template    text,
  p_params      jsonb default '{}'::jsonb,
  p_link        text default null,
  p_collapse    text default null
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ids uuid[];
begin
  select coalesce(array_agg(distinct u), '{}') into v_ids
    from unnest(coalesce(p_user_ids, '{}'::uuid[])) u where u is not null;
  if cardinality(v_ids) = 0 then return; end if;
  insert into public.push_outbox (kind, user_ids, template, params, link, collapse_key)
  values (p_kind, v_ids, p_template, coalesce(p_params, '{}'::jsonb), p_link, p_collapse);
end;
$$;
revoke all on function public.fn_push_enqueue(public.push_kind, uuid[], text, jsonb, text, text)
  from public, anon, authenticated;
grant execute on function public.fn_push_enqueue(public.push_kind, uuid[], text, jsonb, text, text)
  to service_role;

-- -----------------------------------------------------------------------------
-- Claim a batch for the dispatcher (service role only). Rows stuck in
-- 'sending' for > 5 min (crashed dispatcher) are reclaimed.
-- -----------------------------------------------------------------------------
create or replace function public.fn_push_outbox_claim(p_limit int default 50)
returns setof public.push_outbox
language plpgsql
security definer
set search_path = public
as $$
begin
  return query
  update public.push_outbox o
     set status = 'sending', attempts = o.attempts + 1, claimed_at = now()
   where o.id in (
     select x.id from public.push_outbox x
      where x.status = 'pending'
         or (x.status = 'sending' and x.claimed_at < now() - interval '5 minutes')
      order by x.id
      limit greatest(1, least(coalesce(p_limit, 50), 200))
      for update skip locked
   )
  returning o.*;
end;
$$;
revoke all on function public.fn_push_outbox_claim(int) from public, anon, authenticated;
grant execute on function public.fn_push_outbox_claim(int) to service_role;

-- Mark a claimed row: sent, or back to pending / failed after 5 attempts.
create or replace function public.fn_push_outbox_finish(p_id bigint, p_ok boolean, p_error text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.push_outbox
     set status     = case when p_ok then 'sent'
                           when attempts >= 5 then 'failed'
                           else 'pending' end,
         sent_at    = case when p_ok then now() else sent_at end,
         last_error = case when p_ok then null else left(p_error, 500) end
   where id = p_id;
end;
$$;
revoke all on function public.fn_push_outbox_finish(bigint, boolean, text) from public, anon, authenticated;
grant execute on function public.fn_push_outbox_finish(bigint, boolean, text) to service_role;

-- -----------------------------------------------------------------------------
-- Scheduling (guarded: pg_cron / pg_net may be unavailable locally).
--   * push-outbox-dispatch : every minute, POST /process-push-outbox
--   * push-outbox-cleanup  : daily, drop sent/failed rows older than 30 days
-- Vault secrets `project_functions_url` and `internal_functions_key` must be
-- created manually in each environment.
-- -----------------------------------------------------------------------------
do $$
begin
  begin
    create extension if not exists pg_cron;
  exception when others then
    raise notice 'pg_cron not available (%): schedule push-outbox jobs manually.', sqlerrm;
  end;
  begin
    create extension if not exists pg_net;
  exception when others then
    raise notice 'pg_net not available (%): push-outbox dispatch must be scheduled manually.', sqlerrm;
  end;

  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'push-outbox-cleanup';
    perform cron.schedule(
      'push-outbox-cleanup',
      '41 3 * * *',
      $job$delete from public.push_outbox
            where status in ('sent','failed') and created_at < now() - interval '30 days'$job$
    );

    if exists (select 1 from pg_extension where extname = 'pg_net') then
      perform cron.unschedule(jobid) from cron.job where jobname = 'push-outbox-dispatch';
      perform cron.schedule(
        'push-outbox-dispatch',
        '* * * * *',
        $job$
        select net.http_post(
          url     := (select decrypted_secret from vault.decrypted_secrets where name = 'project_functions_url') || '/process-push-outbox',
          headers := jsonb_build_object(
                       'Content-Type', 'application/json',
                       'x-internal-key', (select decrypted_secret from vault.decrypted_secrets where name = 'internal_functions_key')),
          body    := '{}'::jsonb)
        where exists (select 1 from public.push_outbox where status in ('pending','sending'))
        $job$
      );
    end if;
  end if;
end $$;
