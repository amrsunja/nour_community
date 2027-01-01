# 05 — Family Pack

Phases **P6** (backend) and **P7** (app). It depends on P1 (subscriptions) and P5 (deep links).
Design source: Figma → *Screens V2* → *Family plan*. Missing screens (family progress page) must come from the client; follow this spec for their behaviour.

> **Principle (concept §4.5):** "A family space, not a subscription for several people." The owner pays, up to 4 people join, and everyone sees each other's spiritual progress to motivate one another. Personal data stays private.

---

## 1. Business rules (from the signed quote, plus validated decisions)

| # | Rule |
|---|---|
| F1 | A group = **1 owner + up to 4 members** (5 people max). |
| F2 | A user belongs to **at most one group**, as owner or member. |
| F3 | Only a user with an **active `family_owner` entitlement** owns an active group. The group is created automatically when the entitlement first becomes active. |
| F4 | A member is Premium **only while** they are in the group **and** the owner's `family_owner` entitlement is active (including grace period). This is computed server-side at read time. |
| F5 | A member who leaves or is removed becomes free **immediately**. |
| F6 | If the owner's subscription ends, **all members lose Premium**. The group and its history are kept. If the owner resubscribes, everyone gets Premium back automatically. |
| F7 | Invitation = a **6-character code**, valid **48 h**, **single-use**, tied to one seat. It can be shared as a QR code or inside a share message containing a link. A valid code lets the user join **immediately** (no approval). |
| F8 | Joining requires a **linked account** (not anonymous). |
| F9 | Members see each other's: name, avatar, streak, ajr (today, week), today's activity. **Top 5 by cumulative ajr**, filterable by week, month and all time, visible **only inside the family**. |
| F10 | Family goals are predefined: family dhikr, quiz, one dua a day, Ramadan, Qur'an reading. Progress is automatic from each member's activity, and a push goes to all members at each milestone. |
| F11 | Private data never leaves its owner: journal, personal duas, favorites, donations, email, mosques. |
| F12 | Anti-abuse: at most **8 joins per group per rolling 365 days** (`app_config.family_max_joins_per_year`). |
| F13 | The owner can't leave; they **dissolve** the group, which removes all members. Ownership transfer isn't in scope. |
| F14 | A member who also pays their own Premium may join. The app warns them that they can cancel their own subscription; we never cancel it for them. |

## 2. States the UI must handle (quote: "places restantes, invitation en attente, membre parti, groupe complet")

| State | Who sees it | Meaning |
|---|---|---|
| `no_family_free` | free user | Not in a group, not Premium → "Discover Family Pack" + "I have a code". |
| `no_family_solo` | Premium Solo | → "Upgrade to Family" + "I have a code" (with a double-payment warning). |
| `owner_active` | owner | Seats left = 5 − members; pending invites listed with a countdown. |
| `owner_full` | owner | 5/5: the invite button is disabled and shows "Family is full". |
| `owner_inactive` | owner | Family subscription ended → "Renew to restore Premium for your family". |
| `member_active` | member | Normal view + "Leave family". |
| `member_inactive` | member | "Karim's Family Pack has ended" → "Get Premium" / "Leave family". |
| `member_left` / `member_removed` | ex-member | One-time sheet, then `no_family_*`. |
| invite `pending` / `expired` / `revoked` / `accepted` | owner | In the pending list; expired ones disappear after 24 h. |

## 3. Data model (P6 migration `..._family_pack.sql`)

```sql
-- Groups ------------------------------------------------------------------
create table if not exists public.family_groups (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null unique references public.profiles(id) on delete cascade,
  name        text check (name is null or char_length(btrim(name)) between 1 and 40),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- Members (owner is also a row, role='owner') ------------------------------
create table if not exists public.family_members (
  group_id   uuid not null references public.family_groups(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  role       text not null check (role in ('owner','member')),
  joined_at  timestamptz not null default now(),
  primary key (group_id, user_id)
);
create unique index if not exists family_members_one_group_per_user on public.family_members(user_id);       -- F2
create unique index if not exists family_members_one_owner_per_group on public.family_members(group_id) where role = 'owner';

-- Defense in depth for F1: constraint trigger re-checks the seat count
create or replace function public.fn_family_members_seat_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from public.family_members where group_id = new.group_id) > 5 then
    raise exception 'family_full';
  end if;
  return null;
end $$;
drop trigger if exists trg_family_members_seat_guard on public.family_members;
create constraint trigger trg_family_members_seat_guard
  after insert on public.family_members deferrable initially immediate
  for each row execute function public.fn_family_members_seat_guard();

-- Invites -------------------------------------------------------------------
create table if not exists public.family_invites (
  id           uuid primary key default gen_random_uuid(),
  group_id     uuid not null references public.family_groups(id) on delete cascade,
  code         text not null check (code ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$'),
  created_by   uuid not null references public.profiles(id) on delete cascade,
  created_at   timestamptz not null default now(),
  expires_at   timestamptz not null default now() + interval '48 hours',
  status       text not null default 'pending' check (status in ('pending','accepted','revoked','expired')),
  accepted_by  uuid references public.profiles(id) on delete set null,
  accepted_at  timestamptz
);
create unique index if not exists family_invites_pending_code on public.family_invites(code) where status = 'pending';
create index if not exists family_invites_group_idx on public.family_invites(group_id, status);

-- Audit + churn limit (F12) -------------------------------------------------
create table if not exists public.family_events (
  id         bigserial primary key,
  group_id   uuid not null references public.family_groups(id) on delete cascade,
  user_id    uuid,                     -- subject (no FK: survives account deletion)
  actor_id   uuid,
  type       text not null check (type in ('created','joined','left','removed','dissolved','invite_created','invite_revoked','renamed')),
  created_at timestamptz not null default now()
);
create index if not exists family_events_group_type_idx on public.family_events(group_id, type, created_at desc);

-- Join attempts for rate limiting (service role only) ------------------------
create table if not exists public.family_join_attempts (
  id           bigserial primary key,
  user_id      uuid not null references public.profiles(id) on delete cascade,
  attempted_at timestamptz not null default now(),
  success      boolean not null
);
create index if not exists family_join_attempts_user_idx on public.family_join_attempts(user_id, attempted_at desc);
```

**RLS:** enable it on all five tables. **No policies for `authenticated`**: everything goes through the RPCs in §5–§9, which return whitelisted data. Admin read policies (`is_admin()`) are allowed for support.

**Codes:** alphabet `ABCDEFGHJKMNPQRSTUVWXYZ23456789` (31 symbols, without the ambiguous 0/O/1/I/L), length 6, so ≈ 887 M combinations.
- Generate server-side from `extensions.gen_random_bytes` (rejection sampling to avoid modulo bias). Retry on unique collision (max 5 times).
- Display as `K7Q-2MX`.
- Normalize input: uppercase, strip everything except `[A-Z0-9]`, then validate against the regex.

## 4. Entitlement integration

### 4.1 `fn_is_premium` (P6 replaces the P1 version)

```sql
create or replace function public.fn_is_premium(p_user uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select
    exists (select 1 from public.subscriptions s
             where s.user_id = p_user and s.premium_expires_at > now())
    or exists (select 1
                 from public.family_members m
                 join public.family_groups g on g.id = m.group_id
                 join public.subscriptions s on s.user_id = g.owner_id
                where m.user_id = p_user
                  and m.role = 'member'
                  and s.family_owner_expires_at > now());
$$;
```

Also add a helper `fn_family_is_active(p_group uuid) returns boolean` (internal): the owner's `family_owner_expires_at > now()`.

### 4.2 `fn_refresh_entitlements` additions

- Fill in `source = 'family'`, `family_group_id` and `is_family_owner`.
- When the subject is an owner, also refresh **every member** of their group (fan-out ≤ 4).
- Call it from `fn_rc_apply_snapshot`, `fn_family_join`, `fn_family_leave`, `fn_family_remove_member` and `fn_family_dissolve`.

### 4.3 Transitions (in `fn_rc_apply_snapshot`, see 03 §3.6)

- `family_owner` becomes active → `fn_family_ensure_group(owner)`:
  - if the owner is currently a **member** of another group: remove that membership (event `left`, push to that group's owner). The app prevents this case beforehand (§6.5); this is the server's safety net.
  - insert `family_groups` + the owner row in `family_members` (role `owner`) + event `created`, if none exists.
- `family_owner` becomes inactive → push `family_premium_ended` to all members; refresh their entitlements. Leave pending invites in place (joins are refused while the group is inactive).

## 5. RPCs: membership

All are `security definer`, `set search_path = public`, `revoke all from public, anon`, `grant execute to authenticated`. Errors are raised as stable keys.

| Function | Caller | Returns |
|---|---|---|
| `fn_family_create_invite()` | owner | `{invite_id, code, expires_at}` |
| `fn_family_revoke_invite(p_invite_id uuid)` | owner | `void` |
| `fn_family_preview_invite(p_code text)` | any linked user | `{owner_name, owner_avatar_url, group_name, member_count, seats_left, expires_at}` |
| `fn_family_join(p_code text)` | linked user | `fn_family_overview()` payload |
| `fn_family_leave()` | member | `void` |
| `fn_family_remove_member(p_user uuid)` | owner | `void` |
| `fn_family_dissolve()` | owner | `void` |
| `fn_family_rename(p_name text)` | owner | `void` |

### 5.1 `fn_family_create_invite`

1. `auth.uid()` must not be null.
2. The caller must own a group (else `not_family_owner`), and the group must be active (`family_inactive`).
3. `members + pending non-expired invites < 5`, else `family_full`.
4. At most 10 invites created per group per 24 h, else `too_many_invites`.
5. Generate a code, insert the invite, add event `invite_created`, return.

### 5.2 `fn_family_preview_invite`

Rate limited like join (§5.4), because it is an oracle. It records a failed attempt on an invalid code.

| Condition | Result |
|---|---|
| not found / revoked | `invite_invalid` |
| expired | `invite_expired` |
| group inactive | `family_inactive` |
| full | `family_full` |
| otherwise | preview data (**names and avatar only**) |

### 5.3 `fn_family_join(p_code)`, the critical path (one transaction)

```
v_user := auth.uid()                                   → not_authenticated
if coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) → account_required
rate limit (§5.4)                                      → too_many_attempts
v_code := normalize(p_code); if !valid format          → record failure; invite_invalid
select * from family_invites where code = v_code and status = 'pending' for update
  not found                                            → record failure; invite_invalid
  expires_at <= now()  → update status='expired'       → invite_expired
select * from family_groups where id = invite.group_id for update     -- serializes concurrent joins
if not fn_family_is_active(group)                      → family_inactive
if group.owner_id = v_user                             → cannot_join_own_family
if exists member row for v_user:
    same group                                         → already_member
    other group                                        → already_in_family
if (select count(*) from family_members where group_id = g) >= 5      → family_full
if (select count(*) from family_events where group_id = g and type='joined'
      and created_at > now() - interval '365 days') >= app_config.family_max_joins_per_year (default 8)
                                                       → family_join_limit
insert family_members(group_id, user_id, role='member')
update family_invites set status='accepted', accepted_by=v_user, accepted_at=now()
insert family_events(type='joined', user_id=v_user, actor_id=v_user)
insert family_join_attempts(success=true)
perform fn_refresh_entitlements(array[v_user])
insert push_outbox(kind 'family_member_joined', to owner, params {name})
return fn_family_overview()
```

The unique index on `family_members(user_id)` and the seat constraint trigger still protect against races if this logic is ever bypassed.

### 5.4 Rate limit (join + preview)

Failed attempts per user:
- **≥ 5 in 15 minutes** → `too_many_attempts`;
- **≥ 20 in 24 h** → `too_many_attempts`.

**Important:** a `raise` rolls back the whole transaction, including the failed-attempt row. So `fn_family_join` and `fn_family_preview_invite` **don't raise for expected business failures**:
- They return `jsonb` `{ "ok": false, "error": "<key>" }` after inserting the `family_join_attempts` row. The transaction commits, so the attempt is kept.
- On success they return `{ "ok": true, "data": ... }`.
- They `raise` only for unexpected errors and for `not_authenticated`.

The app's `FamilyRemoteDatasource` maps `ok:false` → `ServerException(messageKey: ApiErrorKey.<key>)`. The other family RPCs (no rate limit involved) raise as usual.

In §5.3, "→ record failure; X" therefore means: insert the attempt with `success=false`, then return `{ok:false, error:'X'}`.

### 5.5 `fn_family_leave`, `fn_family_remove_member`, `fn_family_dissolve`

- **leave:** the caller must be `role='member'` (an owner gets `owner_cannot_leave`). Delete the row, add event `left`, refresh, push the owner (`family_member_left`).
- **remove_member(p_user):** the caller is the owner of the group that `p_user` belongs to as `member`; else `not_family_member`. Delete, add event `removed`, refresh, push the removed user (`family_removed`, gentle wording).
- **dissolve:** the caller is the owner. Collect the member ids, `delete from family_groups` (cascades), refresh the collected ids, push them (`family_dissolved`).
- **Account deletion:** a BEFORE DELETE trigger on `profiles`:
  - if the user owns a group → collect the member ids, write an outbox row `family_dissolved` for them, **explicitly** `delete from family_groups where owner_id = old.id`, then call `fn_refresh_entitlements(member_ids)`, all inside the trigger. Their `user_entitlements` rows then say "not premium" right away.
  - if the user is a member → outbox `family_member_left` to the owner.

## 6. App: Family hub, invite and join (P7)

### 6.1 Files

```
features/family/
  data/datasources/family_remote_datasource.dart    # rpc fn_family_*; map {ok:false,error} + exceptions → ApiErrorKey
  data/models/family_overview_model.dart, family_member_model.dart, family_invite_model.dart,
              family_leaderboard_entry_model.dart, family_goal_model.dart, family_invite_preview_model.dart
  data/family_repo.dart
  domain/family_code.dart                           # normalize/format/validate (same alphabet/regex as SQL) + unit tests
  domain/pending_family_invite.dart                 # code kept across onboarding/sign-in (§6.4)
  ui/state_management/family_provider.dart          # FamilyPresenter: overview, actions
  ui/state_management/family_leaderboard_provider.dart
  ui/state_management/family_goals_provider.dart
  ui/state_management/family_join_provider.dart
  ui/pages/family_hub_page.dart, family_join_page.dart, family_scan_page.dart, family_goal_create_page.dart
  ui/widgets/family_seats_row.dart, family_member_card.dart, family_invite_sheet.dart, family_leaderboard.dart,
             family_goal_card.dart, family_state_banners.dart
```

New dependencies (pin exact versions):
- `qr_flutter` to **display** QR codes;
- `mobile_scanner` to **scan** QR codes. It needs a camera permission: iOS `NSCameraUsageDescription` (localized via `InfoPlist.strings`) and Android `CAMERA`. Ask for permission only when the user taps "Scan".

### 6.2 Routes and entry points

| Route | Path | Notes |
|---|---|---|
| Family hub | `/family` | From Profile ("My family") and the Premium welcome screen (Family plan). Push notifications link here. |
| Join | `/family/join?code=K7Q2MX` | From a deep link `/f/{code}`, the onboarding link, Settings → "Join a family", the scan result. |
| Scan | `/family/scan` | Camera page, returns a code. |

### 6.3 Invite sheet (owner)

- Shows the code in large text (`K7Q-2MX`) with a live countdown ("Valid for 47 h").
- **QR code** of the URL `https://nour-community.com/f/K7Q2MX`. Scanning it with the native camera opens the app through universal links, or the web page when the app isn't installed. The in-app scanner accepts both a URL and a raw code.
- **Share** button (`share_plus`), with a localized text (`family_invite_share_message`):
  > "Join my family on Nour 🌙 Use code K7Q-2MX (valid 48 h). https://nour-community.com/f/K7Q2MX"
- **Copy code** button.
- **Revoke** action on each pending invite in the hub.
- Creating an invite = one RPC call. Reuse an existing non-expired pending invite if one exists and the user just reopens the sheet, to avoid burning invites. "New code" is an explicit action.

### 6.4 Join flow (invitee)

```
Entry (deep link / typed / scanned code)
  → validate format locally (FamilyCode.isValid) — invalid → inline error, no network
  → if not signed in at all (no session): store PendingFamilyInvite(code, savedAt), go through Welcome → worshipper onboarding
  → if anonymous: store PendingFamilyInvite, require account link (existing SignIn page, reason=family)
  → fn_family_preview_invite(code) → Preview screen: "Karim invites you to join their Family Pack · 3/5 members"
      + if isPremium && source == own: warning "You already pay for Premium. After joining, you can cancel your own subscription in <store> settings."
      + if user is in another family: blocked state with "Leave current family first"
  → Join (button) → fn_family_join → celebration → Family hub
```

- `PendingFamilyInvite` is kept in memory and in `SharedPreferences`, with a TTL of 48 h. It holds **only the code**.
- It is consumed:
  - by `RootPage` after auth bootstrap, in the same place as `deepLinks.flushPending()`;
  - **at the end of onboarding**. If a pending invite exists, the end-of-onboarding paywall is **skipped** (the user is about to get Premium through the family) and the join preview opens after the account link.
- An onboarding-friendly entry: a discreet "I have a family invite code" link on the **profile-type page** (worshipper path) opens a code input that stores `PendingFamilyInvite`. This is what replaces deferred deep links (06 §2.5).

### 6.5 Buying Family while in someone else's group

On the paywall, if the user is a **member** of a group and selects Family: show the "Leave Karim's family first" dialog, with a "Leave and continue" button that calls `fn_family_leave` and then purchases. The server's safety net is in §4.3.

## 7. Family progress page (part of the hub)

Data comes from `fn_family_overview()`, a single call:

```jsonc
{
  "group": { "id": "...", "name": null, "owner_id": "...", "is_active": true, "seats_total": 5, "seats_used": 3,
             "expires_at": "...",            // owner only (null for members)
             "billing_issue": false },        // owner only
  "me": { "role": "owner" },
  "members": [
    { "user_id": "...", "name": "Karim", "avatar_url": "...", "role": "owner", "joined_at": "...",
      "current_streak": 5, "ajr_today": 120, "ajr_week": 840,
      "today": { "dhikr_done": true, "quick_action_done": false, "streak_counted": false } }
  ],
  "pending_invites": [ { "id": "...", "code": "K7Q2MX", "expires_at": "..." } ],   // owner only, [] for members
  "active_goals": [ /* see §9 */ ]
}
```

- `ajr_today` and `ajr_week` are computed in the **viewer's** local day and week (§8). Today's activity comes from `daily_activity` for each **member's own** local date (`fn_local_date(member)`).
- The function checks membership at call time. Not a member → `{ "group": null }`.
- Columns are whitelisted (R5.1). **Never** `select *` from `profiles`.
- Refresh: on open, pull-to-refresh, app resume, every 60 s while visible, and when a family push is received in the foreground.

UI:
- seats row (filled avatars + empty "+" slots for the owner);
- member cards (avatar, name, streak flame, today's ajr, activity chips);
- the leaderboard (§8);
- goals (§9).

States: loading skeleton, offline (show the cached last overview with an "offline" chip), error + retry, and inactive banners (§2).

## 8. Top 5 leaderboard

`fn_family_leaderboard(p_period text)` with `p_period in ('week','month','all')`. Returns `table(rank int, user_id uuid, name text, avatar_url text, ajr bigint, is_me boolean)`, ordered by `rank`, limit 5.

```
caller must be in a group (else not_family_member)
v_today      := fn_local_date(auth.uid())                     -- viewer's local day
v_offset     := profiles.tz_offset_minutes of viewer
period start (local date):
   week  → date_trunc('week', v_today)::date                  -- ISO Monday (decision O2)
   month → date_trunc('month', v_today)::date
   all   → null
start_ts     := (start_date::timestamp - make_interval(mins => v_offset)) at time zone 'UTC'
per member m:
   lower bound := greatest(start_ts, m.joined_at)  for 'all' → m.joined_at   -- only ajr earned while in this family
   ajr := coalesce(sum(ajr_log.earned_ajr) where user_id = m.user_id and created_at >= lower bound, 0)
rank() over (order by ajr desc), ties share rank; secondary order by name for stable display
```

> **Decision:** "All time" counts ajr earned **since the member joined this family**. It is fair to new members and ignores pre-P0 anomalies (02 §6, P0.5). If the client wants lifetime ajr instead, swap in `profiles.earned_ajr_count`; it's a one-line change.

- Performance: ≤ 5 users, using the existing index `ajr_log(user_id, created_at desc)`. Target < 50 ms. No materialized views needed.
- UI: a segmented control Week / Month / All time; rank 1–3 get subtle accent colours; "me" is highlighted. There is **no shaming copy** for last place.
- Empty state: "No ajr yet this week. Start with today's dhikr" + a button to dhikr.

## 9. Family goals

### 9.1 Catalog (seeded, admin-editable): `family_goal_templates`

| `kind` | Metric (what one activity adds) | Source event | Default target | Default duration |
|---|---|---|---|---|
| `family_dhikr` | Dhikr **repetitions** (`dhikrs.min_count` per completed set) | `ajr_log` insert with `source = 'dhikr'` (one row per completed set, see `fn_dhikr_progress_after_change`) | 1,000 reps × members | 7 days |
| `family_quiz` | 1 per quiz played | `quiz_plays` insert | 3 × members | 7 days |
| `family_daily_dua` | 1 per member per day who did the daily dua | `ajr_log` insert, `source = 'dua'` and `source_id is null` (daily dua) | members × 7 | 7 days |
| `family_quran` | 1 per daily ayah read | `ajr_log` insert, `source = 'ayah'` | members × 7 | 7 days |
| `family_ramadan` | 1 per member per Ramadan day with `streak_counted` | `daily_activity` update `streak_counted` false → true, within Ramadan dates | members × 30 | Ramadan window from `app_config.ramadan_dates` (admin-maintained, e.g. `{"2027": ["2027-02-08","2027-03-09"]}`) |

> When the second quote adds a real Qur'an reading log (pages or ayahs read), switch `family_quran` to that metric. Keep the template row and change only the trigger source.

Verify each source with the current code before implementing. For example, confirm that `submitQuiz` inserts exactly one `quiz_plays` row per play.

### 9.2 Tables

```sql
create table if not exists public.family_goal_templates (
  kind                text primary key,
  target_per_member   int not null check (target_per_member > 0),
  duration_days       int,                  -- null for ramadan (window from app_config)
  is_enabled          boolean not null default true,
  sort_order          int not null default 0
);  -- RLS: read for authenticated, write admin

create table if not exists public.family_goals (
  id           uuid primary key default gen_random_uuid(),
  group_id     uuid not null references public.family_groups(id) on delete cascade,
  kind         text not null references public.family_goal_templates(kind),
  target       int not null check (target > 0),          -- frozen at creation: target_per_member × members
  progress     int not null default 0 check (progress >= 0),
  starts_at    timestamptz not null default now(),
  ends_at      timestamptz not null,
  status       text not null default 'active' check (status in ('active','completed','expired','cancelled')),
  created_by   uuid references public.profiles(id) on delete set null,
  created_at   timestamptz not null default now(),
  completed_at timestamptz
);
create index if not exists family_goals_active_idx on public.family_goals(group_id, kind) where status = 'active';

create table if not exists public.family_goal_milestones (
  goal_id     uuid not null references public.family_goals(id) on delete cascade,
  pct         smallint not null check (pct in (25,50,75,100)),
  reached_at  timestamptz not null default now(),
  primary key (goal_id, pct)              -- idempotent notifications
);

create table if not exists public.family_goal_contributions (     -- for "who contributed" display + dedupe of per-day goals
  goal_id   uuid not null references public.family_goals(id) on delete cascade,
  user_id   uuid not null references public.profiles(id) on delete cascade,
  day       date not null,
  amount    int not null default 0,
  primary key (goal_id, user_id, day)
);
```

RLS: enabled, no client policies. Read through `fn_family_overview` (`active_goals`) and `fn_family_goals(p_include_past boolean)`.

### 9.3 RPCs

| Function | Who | Rules |
|---|---|---|
| `fn_family_create_goal(p_kind text)` | **owner** | The group must be active. Max **3** active goals per group, and no two active goals of the same kind. `target = template.target_per_member × current members`. `ends_at = now() + duration` (or the Ramadan window; refuse with `ramadan_not_active` outside it). Push `family_goal_started` to the members. |
| `fn_family_cancel_goal(p_goal_id uuid)` | owner | status → cancelled. |
| `fn_family_goals(p_include_past boolean)` | members | List with progress, milestones and contributions summed per member (names whitelisted). |

### 9.4 Progress engine (database triggers, same transaction as the activity)

```
AFTER INSERT ON ajr_log           → fn_family_goal_track(new.user_id, kind_for(new), amount_for(new), local_day)
AFTER INSERT ON quiz_plays        → fn_family_goal_track(user, 'family_quiz', 1, day)
AFTER UPDATE OF streak_counted ON daily_activity (false→true) → fn_family_goal_track(user, 'family_ramadan', 1, activity_date)

fn_family_goal_track(u, kind, amount, day):
  begin
    select group_id into g from family_members where user_id = u;          -- O(1) via unique index; exit if null
    if not fn_family_is_active(g) then return;
    for goal in select * from family_goals where group_id = g and kind = kind and status = 'active'
                   and now() between starts_at and ends_at for update loop
       -- per-day kinds (daily_dua, quran, ramadan): only first contribution of (user, day) counts
       insert into family_goal_contributions(goal_id, user_id, day, amount) values (...)
         on conflict (goal_id, user_id, day) do update set amount = family_goal_contributions.amount + excluded.amount
         -- for per-day kinds use "do nothing" and skip if no row inserted
       old := goal.progress; new := least(goal.target, old + amount)
       update family_goals set progress = new, status = case when new >= target then 'completed' else status end,
                               completed_at = case when new >= target then now() end where id = goal.id
       for pct in (25,50,75,100) where old*100 < pct*target and new*100 >= pct*target loop
          insert into family_goal_milestones(goal_id, pct) values (goal.id, pct) on conflict do nothing
          if inserted → insert push_outbox(kind 'family_milestone', to all members of g, template 'family_goal_milestone', params {kind, pct})
       end loop
    end loop
  exception when others then
    raise warning 'family_goal_track failed: %', sqlerrm;   -- NEVER break the ajr award
  end;
```

- Only activity **after** the member joined and inside the goal window counts.
- Contributions of members who leave stay in the goal.
- Expiry: the pg_cron job `family-goals-expire` (`*/30 * * * *`) sets `status = 'expired'` where `status = 'active' and ends_at < now()`. Optional push `family_goal_expired`: not in the quote, so skip it.

## 10. Push notifications for the family (reuses "Part 1" infrastructure)

### 10.1 Why an outbox

Today pushes are only sent edge-to-edge (`callInternal('send-push')`). Family events happen **inside SQL**: join RPCs called by the app, and triggers on ajr. To keep them atomic, SQL writes a row into `push_outbox` in the same transaction, and a dispatcher sends it.

```sql
create table if not exists public.push_outbox (
  id           bigserial primary key,
  kind         public.push_kind not null,
  user_ids     uuid[] not null,
  template     text not null,             -- e.g. 'family_member_joined'
  params       jsonb not null default '{}'::jsonb,   -- {name:'Karim'} / {kind:'family_dhikr', pct:50}
  link         text,                      -- 'https://nour-community.com/family'
  collapse_key text,
  status       text not null default 'pending' check (status in ('pending','sending','sent','failed')),
  attempts     int not null default 0,
  last_error   text,
  created_at   timestamptz not null default now(),
  sent_at      timestamptz
);
create index if not exists push_outbox_pending_idx on public.push_outbox(created_at) where status in ('pending','sending');
-- RLS enabled, no policies (service role only)
```

### 10.2 Dispatcher

- **Edge function `process-push-outbox`** (`verify_jwt = false`, checks `x-internal-key`):
  1. `rpc fn_push_outbox_claim(50)`. It is service-role only and does `update ... set status='sending', attempts = attempts + 1 where id in (select id ... where status='pending' or (status='sending' and claimed > 5 min ago) order by id limit 50 for update skip locked) returning *`.
  2. For each row:
     - render a **localized** title and body per recipient language, using templates in `_shared/push_templates.ts` (11 languages, keyed by `template`);
     - get each recipient's language from their latest `device_tokens.locale`, falling back to `en`;
     - group recipients by language and call `send-push` once per group with `{kind, title, body, data: {link}, userIds, collapseKey}`.
  3. Mark the row `sent`, or `failed` after 5 attempts (else back to `pending`).
- **Trigger:** pg_cron runs every minute and calls the function with `pg_net`:
  ```sql
  select cron.schedule('push-outbox-dispatch', '* * * * *', $$
    select net.http_post(
      url     := (select decrypted_secret from vault.decrypted_secrets where name = 'project_functions_url') || '/process-push-outbox',
      headers := jsonb_build_object('Content-Type','application/json',
                                    'x-internal-key', (select decrypted_secret from vault.decrypted_secrets where name = 'internal_functions_key')),
      body    := '{}'::jsonb)
  $$);
  ```
  - This needs the extensions `pg_net` and `pg_cron` (guarded in the migration, like the payments migration).
  - The **Vault secrets are created manually** in each environment. **Never** put the key in a migration.
  - Document the steps in `backend/SETUP.md`.
- Expected latency is ≤ 60 s, which is fine for family events. Edge functions that already run (the RevenueCat webhook) may also invoke `process-push-outbox` right after their transaction for faster delivery.

### 10.3 New push kinds

The enum migration goes in **its own file**. `family_milestone` already exists. Add:

| `push_kind` | Recipients | Template (EN example) | Preference key |
|---|---|---|---|
| `family_member_joined` | owner | "Amina joined your family 🎉" | `family_updates` group |
| `family_member_left` | owner | "Amina left your family" | `family_updates` |
| `family_removed` | removed user | "You're no longer part of Karim's Family Pack" | always on |
| `family_dissolved` | members | "Karim's Family Pack has been closed" | always on |
| `family_premium_ended` | members | "Karim's Family Pack has ended" | always on |
| `family_billing_issue` | owner | "Payment issue: update your payment method to keep Premium for your family" | always on |
| `family_goal_started` | members | "New family goal: 1,000 dhikr together this week" | `family_milestone` |
| `family_milestone` | all members | "Your family reached 50% of the dhikr goal 🌙" | `family_milestone` |

- Update the `PushKind` union in `send-push/index.ts`.
- Add Settings → Notifications toggles: "Family goals" (`family_milestone`, `family_goal_started`) and "Family updates" (joined/left). The "always on" kinds are transactional and aren't toggleable.
- The `push_prefs` filter in `send-push` must treat those kinds as always enabled.

## 11. Analytics events

| Event | Params |
|---|---|
| `family_hub_viewed` | `role` (`none`/`owner`/`member`), `state` |
| `family_invite_created` | — |
| `family_invite_shared` / `family_invite_qr_shown` / `family_invite_code_copied` | — |
| `family_join_started` | `entry` (`link`/`qr`/`typed`/`onboarding`) |
| `family_join_preview_result` / `family_join_result` | `result` (`ok` or error key) |
| `family_left` / `family_member_removed` / `family_dissolved` | — |
| `family_leaderboard_period_changed` | `period` |
| `family_goal_created` / `family_goal_completed` | `kind` |

Never send codes, names or user ids of other members.

## 12. Error keys (ApiErrorKey + `error_api_*` in 11 ARBs)

`accountRequired`, `inviteInvalid`, `inviteExpired`, `familyFull`, `familyInactive`, `alreadyInFamily`, `alreadyMember`, `cannotJoinOwnFamily`, `familyJoinLimit`, `tooManyAttempts`, `tooManyInvites`, `notFamilyOwner`, `notFamilyMember`, `ownerCannotLeave`, `familyGoalLimit`, `familyGoalDuplicate`, `ramadanNotActive`.

## 13. Acceptance criteria (P6 + P7)

- [ ] Two devices at the same time join the last seat with two codes → exactly one succeeds and the other gets `family_full`.
- [ ] One user can't be in two groups (concurrent joins with two codes → one gets `already_in_family`).
- [ ] An expired code → `invite_expired`; a revoked or unknown code → `invite_invalid`; the 6th wrong code within 15 min → `too_many_attempts`.
- [ ] An anonymous user can't join, and gets the account flow with the code preserved.
- [ ] A member who leaves loses Premium immediately (`fn_is_premium` false within the same request).
- [ ] The owner's sandbox subscription expires → all members lose Premium, get `family_premium_ended`, and the group still exists. The owner resubscribes → the members are Premium again without any action.
- [ ] Leaderboard: a member who isn't in the group gets `not_family_member`. Week, month and all-time numbers match manual SQL sums for a test family across two timezones.
- [ ] A goal reaching 25/50/75/100% sends exactly one push per milestone to every member (even with concurrent activity).
- [ ] Ajr awards never fail because of a goal-tracking error (simulated with a broken goal row).
- [ ] Account deletion of an owner dissolves the group and notifies the members; deletion of a member notifies the owner.
- [ ] No family RPC returns email, journal, personal duas, favorites or donation data (reviewed by reading the SQL).
