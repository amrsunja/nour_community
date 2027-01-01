-- =============================================================================
-- Account deletion for users with donations
-- Why: delete_account() failed for every donor. transactions.user_id,
--      donation_subscriptions.user_id and payouts.created_by were
--      `not null ... on delete restrict`. App Store guideline 5.1.1(v),
--      docs/v2_premium/02_SECURITY_RULES.md R2.9 / R8.1 and
--      docs/legal/01_RGPD_GAP_ANALYSIS.md (P0).
--
--   1. The accounting rows stay, without the user (user_id -> null).
--   2. Issued mosque receipts stay too (they used to be deleted), with a copy
--      of the donor's identity: the mosque must keep them for 6 years.
--   3. Payment triggers accept a payment settled after the deletion.
--   4. Donor lists show a deleted donor as anonymous.
--   5. A recurring donation without a user is cancelled in Stripe by the edge
--      function `cancel-orphan-subscriptions` (queue = the rows themselves).
--
-- delete_account() itself does not change.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Foreign keys: keep the row, drop the link to the person
-- -----------------------------------------------------------------------------
alter table public.transactions           alter column user_id    drop not null;
alter table public.donation_subscriptions alter column user_id    drop not null;
alter table public.payouts                alter column created_by drop not null;
alter table public.mosque_receipts        alter column user_id    drop not null;

alter table public.transactions
  drop constraint if exists transactions_user_id_fkey,
  add  constraint transactions_user_id_fkey
       foreign key (user_id) references public.profiles(id) on delete set null;
alter table public.donation_subscriptions
  drop constraint if exists donation_subscriptions_user_id_fkey,
  add  constraint donation_subscriptions_user_id_fkey
       foreign key (user_id) references public.profiles(id) on delete set null;
alter table public.payouts
  drop constraint if exists payouts_created_by_fkey,
  add  constraint payouts_created_by_fkey
       foreign key (created_by) references public.profiles(id) on delete set null;
alter table public.mosque_receipts
  drop constraint if exists mosque_receipts_user_id_fkey,
  add  constraint mosque_receipts_user_id_fkey
       foreign key (user_id) references public.profiles(id) on delete set null;

comment on column public.transactions.user_id is
  'Null once the donor deleted their account: the accounting record stays, without the person.';
comment on column public.donation_subscriptions.user_id is
  'Null once the donor deleted their account. If the row is not canceled, cancel-orphan-subscriptions stops it in Stripe.';

-- -----------------------------------------------------------------------------
-- 2. Receipts: who the document was issued to, once the account is gone
--    (written by generate-mosque-receipt from now on)
-- -----------------------------------------------------------------------------
alter table public.mosque_receipts
  add column if not exists donor_snapshot jsonb not null default '{}'::jsonb;

comment on column public.mosque_receipts.donor_snapshot is
  'Donor identity on the document: full_name, address_line, postal_code, city, country_code. "backfilled" marks receipts issued before this column: the PDF is the reference.';

update public.mosque_receipts r
   set donor_snapshot = jsonb_strip_nulls(jsonb_build_object(
         'full_name',    coalesce(d.full_name, nullif(btrim(concat_ws(' ', mm.first_name, mm.last_name)), ''), p.name),
         'address_line', d.address_line,
         'postal_code',  d.postal_code,
         'city',         d.city,
         'country_code', d.country_code,
         'backfilled',   true))
  from public.mosque_receipts x
  join public.profiles p                on p.id = x.user_id
  left join public.donor_tax_profiles d on d.user_id = x.user_id
  left join public.mosque_members mm    on mm.user_id = x.user_id and mm.mosque_id = x.mosque_id
 where x.id = r.id
   and r.donor_snapshot = '{}'::jsonb;

-- -----------------------------------------------------------------------------
-- 3. Payment triggers. A pending payment can settle after the deletion: without
--    a user there is no ajr to award (ajr_log.user_id is not null, so the whole
--    payment confirmation failed) and donors_count can't be compared, so it is
--    left as it is.
-- -----------------------------------------------------------------------------
create or replace function public.fn_apply_tx_to_projects()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_became_succeeded boolean := false;
  v_became_refunded  boolean := false;
  c_donation_ajr     constant int := 50;
begin
  if tg_op = 'INSERT' then
    v_became_succeeded := new.status = 'succeeded';
  else
    v_became_succeeded := new.status = 'succeeded' and old.status is distinct from 'succeeded';
    v_became_refunded  := new.status = 'refunded'  and old.status = 'succeeded';
  end if;

  if v_became_succeeded then
    update public.impact_projects p
       set collected_amount = p.collected_amount + i.amount,
           donors_count     = p.donors_count + case
             when new.user_id is null or exists (
               select 1
                 from public.transactions t2
                 join public.transaction_items i2 on i2.transaction_id = t2.id
                where t2.user_id = new.user_id
                  and t2.status  = 'succeeded'
                  and t2.id     <> new.id
                  and i2.impact_project_id = i.impact_project_id
             ) then 0 else 1 end
      from public.transaction_items i
     where i.transaction_id = new.id
       and p.id = i.impact_project_id;

    -- Ajr for the deed (once per transaction).
    if new.user_id is not null and not exists (
      select 1 from public.ajr_log
       where user_id = new.user_id and source = 'donation' and source_id = new.id
    ) then
      insert into public.ajr_log (user_id, earned_ajr, source, source_id)
      values (new.user_id, c_donation_ajr, 'donation', new.id);

      begin
        perform public.fn_mark_daily_activity(new.user_id, 'quick_action');
      exception when others then
        -- Streak bookkeeping must never block a payment confirmation.
        null;
      end;
    end if;

  elsif v_became_refunded then
    update public.impact_projects p
       set collected_amount = greatest(0, p.collected_amount - i.amount),
           donors_count     = greatest(0, p.donors_count - case
             when new.user_id is null or exists (
               select 1
                 from public.transactions t2
                 join public.transaction_items i2 on i2.transaction_id = t2.id
                where t2.user_id = new.user_id
                  and t2.status  = 'succeeded'
                  and t2.id     <> new.id
                  and i2.impact_project_id = i.impact_project_id
             ) then 0 else 1 end)
      from public.transaction_items i
     where i.transaction_id = new.id
       and p.id = i.impact_project_id;
  end if;

  return new;
end $$;

create or replace function public.fn_apply_tx_to_mosque() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_succ boolean; v_ref boolean;
begin
  if new.mosque_campaign_id is null then return new; end if;
  if tg_op = 'INSERT' then
    v_succ := new.status = 'succeeded'; v_ref := false;
  else
    v_succ := new.status = 'succeeded' and old.status is distinct from 'succeeded';
    v_ref  := new.status = 'refunded'  and old.status = 'succeeded';
  end if;
  perform set_config('nour.trusted', 'on', true);
  if v_succ then
    update public.mosque_campaigns c
       set collected_amount = c.collected_amount + new.amount_total,
           donors_count = c.donors_count + case when new.user_id is null or exists (
             select 1 from public.transactions t
              where t.user_id = new.user_id and t.status = 'succeeded' and t.id <> new.id
                and t.mosque_campaign_id = new.mosque_campaign_id) then 0 else 1 end
     where c.id = new.mosque_campaign_id;
  elsif v_ref then
    update public.mosque_campaigns c
       set collected_amount = greatest(0, c.collected_amount - new.amount_total)
     where c.id = new.mosque_campaign_id;
  end if;
  return new;
end $$;

-- -----------------------------------------------------------------------------
-- 4. Donor lists. Deleted donors are masked like anonymous ones.
-- -----------------------------------------------------------------------------
create or replace function public.fn_project_recent_donors(
  p_project_id bigint,
  p_limit      int default 3
)
returns table (user_id uuid, avatar_url text, name text)
language sql
stable
security definer
set search_path = public
as $$
  select d.user_id, pr.avatar_url, pr.name
    from (
      select t.user_id, max(t.created_at) as last_at
        from public.transactions t
        join public.transaction_items i on i.transaction_id = t.id
       where i.impact_project_id = p_project_id
         and t.status = 'succeeded'
         and t.is_anonymous = false
         and t.user_id is not null
       group by t.user_id
       order by last_at desc
       limit greatest(1, least(coalesce(p_limit, 3), 10))
    ) d
    join public.profiles pr on pr.id = d.user_id;
$$;

create or replace function public.fn_mosque_campaign_recent_donors(p_campaign_id bigint, p_limit int default 3)
returns table (user_id uuid, avatar_url text, name text)
language sql stable security definer set search_path = public as $$
  select d.user_id, pr.avatar_url, pr.name
    from (select t.user_id, max(t.created_at) last_at from public.transactions t
           where t.mosque_campaign_id = p_campaign_id and t.status = 'succeeded' and t.is_anonymous = false
             and t.user_id is not null
           group by t.user_id order by last_at desc limit greatest(1, least(coalesce(p_limit, 3), 10))) d
    join public.profiles pr on pr.id = d.user_id;
$$;

create or replace function public.fn_mosque_donors(
  p_mosque_id bigint, p_year int default null, p_type text default null, p_limit int default 50, p_offset int default 0
) returns table (
  transaction_id bigint, created_at timestamptz, amount numeric, type public.tx_type, is_anonymous boolean,
  is_recurring boolean, user_id uuid, name text, avatar_url text, email text, campaign_title text, receipt_id bigint
)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (public.is_mosque_admin(p_mosque_id) or public.is_admin()) then raise exception 'forbidden'; end if;
  return query
  select t.id, t.created_at, t.amount_total, t.type, t.is_anonymous or t.user_id is null, t.subscription_id is not null,
         case when t.is_anonymous then null else t.user_id end,
         case when t.is_anonymous or t.user_id is null then 'Anonymous' else p.name end,
         case when t.is_anonymous then null else p.avatar_url end,
         case when t.is_anonymous then null else u.email::text end,
         c.title,
         (select r.id from public.mosque_receipts r where r.transaction_id = t.id limit 1)
    from public.transactions t
    left join public.profiles p on p.id = t.user_id
    left join auth.users u on u.id = t.user_id
    left join public.mosque_campaigns c on c.id = t.mosque_campaign_id
   where t.mosque_id = p_mosque_id and t.status = 'succeeded'
     and (p_year is null or extract(year from t.created_at) = p_year)
     and (p_type is null or t.type::text = p_type)
   order by t.created_at desc
   limit greatest(1, least(coalesce(p_limit, 50), 500)) offset greatest(0, coalesce(p_offset, 0));
end $$;

-- -----------------------------------------------------------------------------
-- 5. Recurring donations left without a user: stop them in Stripe.
--    The queue is the table itself, so a deletion can't lose the request.
-- -----------------------------------------------------------------------------
alter table public.donation_subscriptions
  add column if not exists orphan_cancel_attempts int not null default 0,
  add column if not exists orphan_cancel_tried_at timestamptz;

create index if not exists donation_subscriptions_orphan_idx
  on public.donation_subscriptions(id)
  where user_id is null and status <> 'canceled' and stripe_subscription_id is not null;

-- Next rows to cancel (service role only). Retries wait 5, 20, 45... minutes,
-- at most one day, and never stop: giving up would keep charging someone.
create or replace function public.fn_orphan_subscriptions_claim(p_limit int default 20)
returns table (id bigint, stripe_subscription_id text, stripe_account_id text)
language plpgsql
security definer
set search_path = public
as $$
begin
  return query
  update public.donation_subscriptions s
     set orphan_cancel_attempts = s.orphan_cancel_attempts + 1,
         orphan_cancel_tried_at = now()
   where s.id in (
     select x.id from public.donation_subscriptions x
      where x.user_id is null
        and x.status <> 'canceled'
        and x.stripe_subscription_id is not null
        and (x.orphan_cancel_tried_at is null
             or x.orphan_cancel_tried_at < now() - make_interval(
                  mins => least(5 * least(x.orphan_cancel_attempts, 17) ^ 2, 1440)::int))
      order by x.orphan_cancel_tried_at nulls first, x.id
      limit greatest(1, least(coalesce(p_limit, 20), 100))
      for update skip locked
   )
  returning s.id, s.stripe_subscription_id, s.stripe_account_id;
end;
$$;
revoke all on function public.fn_orphan_subscriptions_claim(int) from public, anon, authenticated;
grant execute on function public.fn_orphan_subscriptions_claim(int) to service_role;

-- Every 5 minutes, only when there is something to cancel. Same Vault secrets
-- as push-outbox-dispatch (backend/SETUP.md §8).
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron')
     and exists (select 1 from pg_extension where extname = 'pg_net') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'orphan-subscriptions-cancel';
    perform cron.schedule(
      'orphan-subscriptions-cancel',
      '*/5 * * * *',
      $job$
      select net.http_post(
        url     := (select decrypted_secret from vault.decrypted_secrets where name = 'project_functions_url') || '/cancel-orphan-subscriptions',
        headers := jsonb_build_object(
                     'Content-Type', 'application/json',
                     'x-internal-key', (select decrypted_secret from vault.decrypted_secrets where name = 'internal_functions_key')),
        body    := '{}'::jsonb)
      where exists (select 1 from public.donation_subscriptions
                     where user_id is null and status <> 'canceled' and stripe_subscription_id is not null)
      $job$
    );
  else
    raise notice 'pg_cron / pg_net not available: schedule orphan-subscriptions-cancel manually, or deleted accounts keep being charged.';
  end if;
end $$;
