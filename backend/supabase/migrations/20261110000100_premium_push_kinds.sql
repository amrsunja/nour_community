-- =============================================================================
-- Premium / Family — new push kinds.
-- Why: docs/v2_premium/05_FAMILY_PACK.md §10.3. Enum values must be added in a
--      migration of their own, before any code that uses them.
-- `family_milestone` already exists (20260906000100_mosques_enums.sql).
-- =============================================================================

alter type public.push_kind add value if not exists 'family_member_joined';
alter type public.push_kind add value if not exists 'family_member_left';
alter type public.push_kind add value if not exists 'family_removed';
alter type public.push_kind add value if not exists 'family_dissolved';
alter type public.push_kind add value if not exists 'family_premium_ended';
alter type public.push_kind add value if not exists 'family_billing_issue';
alter type public.push_kind add value if not exists 'family_goal_started';
