-- =============================================================================
-- Universe quizzes (Quiz History) count like the daily quiz
-- Why: the dashboard "Quiz" quick action now opens a picker (Daily quiz or
--      Universes). A finished universe level must count everywhere a daily
--      quiz play counts:
--        * streak (quick action) + streak reward: already done by
--          fn_qh_finish -> fn_mark_daily_activity(uid, 'quick_action', day),
--          exactly like submitQuiz. Nothing to change.
--        * family "quiz" goal (family_quiz): only fed by quiz_plays inserts
--          (trg_quiz_plays_family_goals). Added here with a trigger on
--          qh_attempts finishing.
--
-- Nothing touches quiz_plays, getQuiz, submitQuiz or fn_qh_finish, so the
-- daily-quiz limit (2 plays/day) and old app versions behave exactly as before.
-- Idempotent.
-- =============================================================================

create or replace function public.fn_family_goal_on_qh_finish()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Only the in_progress -> passed/failed transition (fn_qh_finish runs it
  -- once per attempt; finishing twice is a no-op there).
  if old.status = 'in_progress'
     and new.status in ('passed', 'failed')
     and exists (select 1 from public.family_members where user_id = new.user_id) then
    perform public.fn_family_goal_track(
      new.user_id, 'family_quiz', 1, public.fn_local_date(new.user_id));
  end if;
  return null;
exception when others then
  -- Never block finishing a level because of a family goal.
  raise warning 'fn_family_goal_on_qh_finish failed: %', sqlerrm;
  return null;
end;
$$;
revoke all on function public.fn_family_goal_on_qh_finish() from public, anon, authenticated;

drop trigger if exists trg_qh_attempts_family_goals on public.qh_attempts;
create trigger trg_qh_attempts_family_goals
  after update of status on public.qh_attempts
  for each row execute function public.fn_family_goal_on_qh_finish();
