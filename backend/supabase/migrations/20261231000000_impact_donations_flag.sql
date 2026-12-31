-- =============================================================================
-- Impact project donations: remote on/off flag
-- Why: same switch as mosque_donations_enabled, for the impact projects.
--
-- When false, the app hides every way to donate to an impact project (Donate
-- button, donation tiers, "Give zakat"). The projects themselves stay visible.
--
-- Ships true, so nothing changes until it is turned off. App versions released
-- before this flag do not read it and keep working as they do today, which is
-- why the payment edge functions do not check it.
--
-- To turn it off:
--   update public.app_config set value = 'false'::jsonb, updated_at = now()
--   where key = 'impact_donations_enabled';
-- =============================================================================

insert into public.app_config (key, value) values
  ('impact_donations_enabled', 'true'::jsonb)
on conflict (key) do nothing;
