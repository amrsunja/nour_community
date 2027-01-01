-- =============================================================================
-- Account deletion for users with donations (02 R2.9 / R8.1, App Store 5.1.1(v))
-- Migration under test: 20261231000100_donor_account_deletion.sql
--
-- Run: supabase test db
-- =============================================================================
begin;
create extension if not exists pgtap with schema extensions;
select plan(39);

create schema if not exists nour_test;
grant usage on schema nour_test to public;

create or replace function nour_test.new_user(p_id uuid, p_name text)
returns uuid language plpgsql as $$
begin
  insert into auth.users (id, email, raw_user_meta_data)
  values (p_id, p_id::text || '@test.nour.local', jsonb_build_object('name', p_name));
  update public.profiles set name = p_name where id = p_id;
  return p_id;
end $$;

create or replace function nour_test.login(p_user uuid)
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $$;

-- Donor (1), another donor (2), mosque manager (3), Nour admin (4)
select nour_test.new_user('e0000000-0000-4000-8000-000000000001', 'Donor');
select nour_test.new_user('e0000000-0000-4000-8000-000000000002', 'Other donor');
select nour_test.new_user('e0000000-0000-4000-8000-000000000003', 'Manager');
select nour_test.new_user('e0000000-0000-4000-8000-000000000004', 'Admin');

insert into public.partner_organizations (id, name_en, name_fr, name_ar) values (990001, 'Test org', 'Test org', 'Test org');
insert into public.project_categories (id, title_en, title_fr, title_ar) values (990001, 'Test', 'Test', 'Test');
insert into public.impact_projects (id, organization_id, project_category_id, title_en, title_fr, title_ar, required_amount)
  values (990001, 990001, 990001, 'Test project', 'Test project', 'Test project', 1000);

select set_config('nour.trusted', 'on', true);
insert into public.mosques (id, name, email, status) values (990001, 'Test mosque', 'mosque@test.nour.local', 'approved');
insert into public.mosque_admins (mosque_id, user_id) values (990001, 'e0000000-0000-4000-8000-000000000003');
select set_config('nour.trusted', 'off', true);

-- Subscriptions of the donor: active impact, active mosque, already canceled,
-- never confirmed (no Stripe id). Plus an active one of the other donor.
insert into public.donation_subscriptions
  (id, user_id, impact_project_id, mosque_id, type, amount, interval, status, stripe_subscription_id, stripe_account_id) values
  (990001, 'e0000000-0000-4000-8000-000000000001', 990001, null, 'donation',      10, 'month', 'active',     'sub_impact',   null),
  (990002, 'e0000000-0000-4000-8000-000000000001', null, 990001, 'mosque_sadaqa', 10, 'month', 'active',     'sub_mosque',   'acct_1'),
  (990003, 'e0000000-0000-4000-8000-000000000001', 990001, null, 'donation',      10, 'month', 'canceled',   'sub_canceled', null),
  (990004, 'e0000000-0000-4000-8000-000000000001', 990001, null, 'donation',      10, 'month', 'incomplete', null,           null),
  (990005, 'e0000000-0000-4000-8000-000000000002', 990001, null, 'donation',      10, 'month', 'active',     'sub_other',    null);

insert into public.transactions (id, user_id, type, status, amount_total, amount_charged, mosque_id, subscription_id) values
  (990001, 'e0000000-0000-4000-8000-000000000001', 'donation',      'pending',   20, 20, null,   null),
  (990002, 'e0000000-0000-4000-8000-000000000001', 'mosque_sadaqa', 'succeeded', 30, 30, 990001, null),
  (990003, 'e0000000-0000-4000-8000-000000000001', 'donation',      'pending',   40, 40, null,   null),
  (990004, 'e0000000-0000-4000-8000-000000000002', 'mosque_sadaqa', 'succeeded', 50, 50, 990001, null);
insert into public.transaction_items (transaction_id, impact_project_id, amount) values (990001, 990001, 20), (990003, 990001, 40);
update public.transactions set status = 'succeeded' where id = 990001;

insert into public.mosque_receipts (id, mosque_id, user_id, transaction_id, year, number, amount, storage_path, donor_snapshot) values
  (990001, 990001, 'e0000000-0000-4000-8000-000000000001', 990002, 2026, '990001-2026-0001', 30, '990001/x/1.pdf',
   '{"full_name":"Donor Legal Name","city":"Paris"}');

select is((select collected_amount from public.impact_projects where id = 990001), 20.00::numeric, 'setup: the gift is counted');
select is((select donors_count from public.impact_projects where id = 990001)::int, 1, 'setup: one donor');

-- ---------------------------------------------------------------------------
-- Nothing is orphaned before the deletion
-- ---------------------------------------------------------------------------
select is((select count(*) from public.fn_orphan_subscriptions_claim(20))::int, 0, 'nothing to cancel while the donor exists');

-- ---------------------------------------------------------------------------
-- The donor deletes their account
-- ---------------------------------------------------------------------------
select nour_test.login('e0000000-0000-4000-8000-000000000001');
select lives_ok('select public.delete_account()', 'a donor can delete their account');
reset role;

select is((select count(*) from auth.users where id = 'e0000000-0000-4000-8000-000000000001')::int, 0, 'the auth user is gone');
select is((select count(*) from public.profiles where id = 'e0000000-0000-4000-8000-000000000001')::int, 0, 'the profile is gone');

-- Accounting rows stay, without the person.
select is((select count(*) from public.transactions where id in (990001, 990002, 990003))::int, 3, 'the transactions stay');
select is((select count(*) from public.transactions where id in (990001, 990002, 990003) and user_id is not null)::int, 0,
          'the transactions lose their user');
select is((select amount_total from public.transactions where id = 990001), 20.00::numeric, 'the amount is untouched');
select is((select count(*) from public.transaction_items where transaction_id in (990001, 990003))::int, 2, 'the breakdown stays');
select is((select count(*) from public.donation_subscriptions where id between 990001 and 990004 and user_id is null)::int, 4,
          'the subscriptions stay without a user');
select is((select collected_amount from public.impact_projects where id = 990001), 20.00::numeric, 'the project total does not move');
select is((select donors_count from public.impact_projects where id = 990001)::int, 1, 'the donor count does not move');
select is((select user_id from public.transactions where id = 990004), 'e0000000-0000-4000-8000-000000000002'::uuid,
          'other donors are untouched');

-- Issued tax receipts stay, with the identity they were issued to.
select is((select count(*) from public.mosque_receipts where id = 990001 and user_id is null)::int, 1, 'the receipt stays without its user');
select is((select donor_snapshot ->> 'full_name' from public.mosque_receipts where id = 990001), 'Donor Legal Name',
          'the receipt keeps who it was issued to');
select is((select transaction_id from public.mosque_receipts where id = 990001), 990002::bigint, 'the receipt keeps its gift');

-- ---------------------------------------------------------------------------
-- Payments that settle or are refunded after the deletion
-- ---------------------------------------------------------------------------
select lives_ok($$update public.transactions set status = 'succeeded' where id = 990003$$,
                'a pending payment can settle after the deletion');
select is((select collected_amount from public.impact_projects where id = 990001), 60.00::numeric, 'and it counts for the project');
select is((select count(*) from public.ajr_log where source = 'donation' and source_id = 990003)::int, 0, 'no ajr without a user');
select lives_ok($$update public.transactions set status = 'refunded' where id = 990003$$, 'it can be refunded');
select is((select collected_amount from public.impact_projects where id = 990001), 20.00::numeric, 'and the refund is deducted');
select is((select donors_count from public.impact_projects where id = 990001)::int, 1, 'donors_count is left alone');
select lives_ok($$insert into public.transactions (user_id, type, status, amount_total, amount_charged, mosque_id)
                  values (null, 'mosque_sadaqa', 'succeeded', 10, 10, 990001)$$,
                'a late subscription invoice can still be booked');

-- A living donor still gets the ajr.
insert into public.transactions (id, user_id, type, status, amount_total, amount_charged)
  values (990005, 'e0000000-0000-4000-8000-000000000002', 'donation', 'succeeded', 5, 5);
select is((select count(*) from public.ajr_log where source = 'donation' and source_id = 990005)::int, 1, 'a living donor still earns ajr');

-- ---------------------------------------------------------------------------
-- Donor lists
-- ---------------------------------------------------------------------------
select nour_test.login('e0000000-0000-4000-8000-000000000003');
select is((select is_anonymous from public.fn_mosque_donors(990001) where transaction_id = 990002), true, 'a deleted donor is masked');
select is((select name from public.fn_mosque_donors(990001) where transaction_id = 990002), 'Anonymous',
          'with a name (the app crashes on a null one)');
select is((select name from public.fn_mosque_donors(990001) where transaction_id = 990004), 'Other donor', 'other donors keep their name');
select is((select receipt_id from public.fn_mosque_donors(990001) where transaction_id = 990002), 990001::bigint,
          'the mosque still finds the receipt');
reset role;
select is((select count(*) from public.fn_project_recent_donors(990001, 3))::int, 0, 'recent donors skip deleted accounts');

-- ---------------------------------------------------------------------------
-- Cancellation queue
-- ---------------------------------------------------------------------------
create temp table claimed as select * from public.fn_orphan_subscriptions_claim(20);
select is((select array_agg(stripe_subscription_id order by id) from claimed), array['sub_impact', 'sub_mosque'],
          'only live Stripe subscriptions of deleted accounts are claimed');
select is((select stripe_account_id from claimed where stripe_subscription_id = 'sub_mosque'), 'acct_1',
          'with the connected account of the mosque');
select is((select count(*) from public.fn_orphan_subscriptions_claim(20))::int, 0, 'a claimed row waits before the next try');
update public.donation_subscriptions set orphan_cancel_tried_at = now() - interval '6 minutes' where id = 990001;
select is((select count(*) from public.fn_orphan_subscriptions_claim(20))::int, 1, 'a failed one is retried after 5 minutes');
update public.donation_subscriptions set orphan_cancel_attempts = 100000, orphan_cancel_tried_at = now() - interval '25 hours' where id = 990001;
select is((select count(*) from public.fn_orphan_subscriptions_claim(20))::int, 1, 'and never given up, at least once a day');
update public.donation_subscriptions set status = 'canceled', orphan_cancel_tried_at = null where id in (990001, 990002);
select is((select count(*) from public.fn_orphan_subscriptions_claim(20))::int, 0, 'canceled rows leave the queue');
select is(has_function_privilege('authenticated', 'public.fn_orphan_subscriptions_claim(int)', 'execute'), false,
          'clients cannot claim');
select is(has_function_privilege('anon', 'public.fn_orphan_subscriptions_claim(int)', 'execute'), false, 'neither can anon');

-- ---------------------------------------------------------------------------
-- An admin who recorded payouts can leave too
-- ---------------------------------------------------------------------------
insert into public.payouts (id, organization_id, type, amount, method, created_by)
  values (990001, 990001, 'donation', 5, 'bank', 'e0000000-0000-4000-8000-000000000004');
delete from auth.users where id = 'e0000000-0000-4000-8000-000000000004';
select is((select count(*) from public.payouts where id = 990001 and created_by is null)::int, 1, 'the payout stays without its author');

select * from finish();
rollback;
