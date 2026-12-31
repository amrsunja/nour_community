-- =============================================================================
-- Premium / Family — monitoring queries (docs/v2_premium/07 §6).
-- First 30 days: daily. Then weekly. Run in the SQL editor (service role).
-- =============================================================================

-- Webhook failures (should be 0)
select type, count(*) from public.revenuecat_events
 where error is not null and error <> 'no_known_user' and received_at > now() - interval '7 days'
 group by 1;

-- Events for unknown users (anonymous RevenueCat ids, deleted accounts…)
select count(*) from public.revenuecat_events
 where error = 'no_known_user' and received_at > now() - interval '7 days';

-- Premium per the snapshot but not synced for > 48 h (missed renewal webhooks?)
select user_id, premium_expires_at, last_synced_at from public.subscriptions
 where premium_expires_at > now() and last_synced_at < now() - interval '48 hours';

-- Cache drift: realtime cache says premium but the single truth says no (should be 0
-- apart from rows expiring in the last 15 minutes)
select e.user_id, e.expires_at from public.user_entitlements e
 where e.is_premium and not public.fn_is_premium(e.user_id);

-- Active subscribers by plan / environment (sandbox excluded from business metrics)
select plan, environment, count(*) from public.subscriptions
 where premium_expires_at > now() group by 1, 2 order by 1, 2;

-- Push outbox health
select status, count(*) from public.push_outbox where created_at > now() - interval '1 day' group by 1;
select id, template, attempts, last_error from public.push_outbox where status = 'failed' order by id desc limit 50;

-- Family health
select count(*) filter (where public.fn_family_is_active(id)) as active, count(*) as total from public.family_groups;
select g.id, count(m.*) as people from public.family_groups g join public.family_members m on m.group_id = g.id
 group by 1 order by 2 desc limit 20;

-- Join abuse: users with many failed attempts in 24 h
select user_id, count(*) from public.family_join_attempts
 where not success and attempted_at > now() - interval '24 hours'
 group by 1 having count(*) >= 10 order by 2 desc;

-- P0.5: users above the 99th percentile of lifetime ajr (manual review, no history rewrite)
with t as (select user_id, sum(earned_ajr) s from public.ajr_log group by 1)
select * from t where s > (select percentile_cont(0.99) within group (order by s) from t) order by s desc;
