#!/usr/bin/env bash
# Two widget batches sent at the same time (HOME_PREMIUM_WIDGETS_IMPLEMENTATION.md §3.2).
#   * the same id 20 times in parallel → applied once
#   * 20 different ids in parallel     → every increment kept
#   * the last two days of a gap completed in parallel → one run
# LOCAL database only: it creates a user and deletes it.
# Run: DB_URL=postgresql://postgres:postgres@127.0.0.1:54322/postgres tests/concurrency/widget_dhikr_race.sh
set -euo pipefail
: "${DB_URL:?set DB_URL to a LOCAL database}"
case "$DB_URL" in *127.0.0.1*|*localhost*|*host=/*) ;; *) echo "Refusing: DB_URL is not local"; exit 1;; esac

U=c0000000-0000-4000-8000-0000000000ff
sql() { psql "$DB_URL" -qtAX -v ON_ERROR_STOP=1 "$@"; }
clean() { sql -c "delete from auth.users where id='$U'; delete from public.profiles where id='$U'; delete from public.dhikrs where id=990009" >/dev/null; }
trap clean EXIT
clean
sql -c "insert into auth.users(id,email) values ('$U','race@test.nour.local')" \
    -c "insert into public.dhikrs(id,arabic_text,transcription_en,transcription_fr,translation_en,translation_fr,min_count,ajr) values (990009,'x','x','x','x','x',10,5)"

call() {
  sql -c "begin; select set_config('request.jwt.claims','{\"sub\":\"$U\",\"role\":\"authenticated\"}',true); set local role authenticated;
          select public.fn_widget_add_dhikr('$1',990009,(now() at time zone 'utc')::date,1); commit;" >/dev/null
}
mark() { sql -c "select public.fn_mark_daily_activity('$U','$1','$2')" >/dev/null; }
count() { sql -c "select coalesce(sum(current_count),0) from public.dhikr_progress where user_id='$U' and dhikr_id=990009"; }
check() { if [ "$2" = "$3" ]; then echo "ok - $1"; else echo "NOT OK - $1: got $2, want $3"; exit 1; fi; }

for _ in $(seq 20); do call d0000000-0000-4000-8000-0000000000aa & done; wait
check "same batch in parallel is applied once" "$(count)" 1

for i in $(seq 10 29); do call "d0000000-0000-4000-8000-0000000001$i" & done; wait
check "different batches in parallel all count" "$(count)" 21
check "ajr awarded once per completed round" "$(sql -c "select sum(earned_ajr) from public.ajr_log where user_id='$U' and source='dhikr'")" 10

for d in 2026-03-01 2026-03-02 2026-03-03 2026-03-04; do mark dhikr $d; done
mark quick_action 2026-03-01; mark quick_action 2026-03-02
mark quick_action 2026-03-04 & mark quick_action 2026-03-03 & wait
check "two days completed in parallel make one run" \
  "$(sql -c "select streak_days||'/'||last_streak_date from public.profiles where id='$U'")" "4/2026-03-04"
