/**
 * Family Pack — join race test (docs/v2_premium/07_TESTING_AND_RELEASE.md §2.2,
 * acceptance criteria 05_FAMILY_PACK.md §13).
 *
 *   Scenario 1: 10 parallel fn_family_join calls, 10 valid codes, a group with
 *               exactly 1 free seat           → exactly 1 success, 9 × family_full.
 *   Scenario 2: 2 parallel joins of the SAME user into two different groups
 *                                             → exactly 1 success, 1 × already_in_family.
 *
 * The joins go through the real path (anon key + user JWT → PostgREST → RPC),
 * so they hit the row locks, the unique index and the seat trigger exactly like
 * the app does. Setup/cleanup uses the service role (subscriptions can only be
 * written by fn_rc_apply_snapshot, and 10 pending codes for a 4/5 group can't be
 * created through fn_family_create_invite by design).
 *
 * NEVER run against production: it rewrites the test users' family state.
 *
 * Usage
 *   SUPABASE_URL=http://127.0.0.1:54321 \
 *   SUPABASE_ANON_KEY=... \
 *   SUPABASE_SERVICE_ROLE_KEY=... \
 *   FAMILY_RACE_PASSWORD='some-test-password' \
 *   deno run --allow-net --allow-env backend/supabase/tests/concurrency/family_join_race.ts [--create-users]
 *
 * Test users (email / password sign-in, NOT anonymous), all with password
 * $FAMILY_RACE_PASSWORD:
 *   race-owner-a@nour.test, race-owner-b@nour.test          (family owners)
 *   race-filler-1..3@nour.test                              (fill group A to 4/5)
 *   race-joiner-01..10@nour.test                            (scenario 1)
 *   race-solo@nour.test                                     (scenario 2)
 * Pre-create them in the local/staging project (Studio → Authentication), or
 * pass --create-users to create the missing ones with the admin API.
 *
 * Exit code 0 when both scenarios pass, 1 otherwise. Safe to re-run: every run
 * resets the test users' family state first.
 */
import { createClient, SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2";

const SUPABASE_URL = mustEnv("SUPABASE_URL");
const ANON_KEY = mustEnv("SUPABASE_ANON_KEY");
const SERVICE_KEY = mustEnv("SUPABASE_SERVICE_ROLE_KEY");
const PASSWORD = mustEnv("FAMILY_RACE_PASSWORD");
const CREATE_USERS = Deno.args.includes("--create-users");

const OWNER_A = "race-owner-a@nour.test";
const OWNER_B = "race-owner-b@nour.test";
const FILLERS = [1, 2, 3].map((i) => `race-filler-${i}@nour.test`);
const JOINERS = Array.from({ length: 10 }, (_, i) => `race-joiner-${String(i + 1).padStart(2, "0")}@nour.test`);
const SOLO = "race-solo@nour.test";
const ALL_EMAILS = [OWNER_A, OWNER_B, ...FILLERS, ...JOINERS, SOLO];

const CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";

const admin = createClient(SUPABASE_URL, SERVICE_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});

function mustEnv(name: string): string {
  const v = Deno.env.get(name);
  if (!v) {
    console.error(`Missing env ${name} (see the header of this file).`);
    Deno.exit(2);
  }
  return v;
}

function check<T>(res: { data: T; error: unknown }, what: string): T {
  if (res.error) throw new Error(`${what}: ${JSON.stringify(res.error)}`);
  return res.data;
}

function randomCode(): string {
  // Rejection sampling, like fn_family_generate_code (bytes ≥ 248 dropped).
  let out = "";
  while (out.length < 6) {
    for (const b of crypto.getRandomValues(new Uint8Array(16))) {
      if (b < 248) out += CODE_ALPHABET[b % 31];
      if (out.length === 6) break;
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// Users
// ---------------------------------------------------------------------------
async function resolveUserIds(): Promise<Map<string, string>> {
  const ids = new Map<string, string>();
  for (let page = 1; page < 50; page++) {
    const data = check(await admin.auth.admin.listUsers({ page, perPage: 1000 }), "listUsers");
    for (const u of data.users) if (u.email && ALL_EMAILS.includes(u.email)) ids.set(u.email, u.id);
    if (data.users.length < 1000) break;
  }
  const missing = ALL_EMAILS.filter((e) => !ids.has(e));
  if (missing.length && CREATE_USERS) {
    for (const email of missing) {
      const data = check(
        await admin.auth.admin.createUser({
          email,
          password: PASSWORD,
          email_confirm: true,
          user_metadata: { name: email.split("@")[0] },
        }),
        `createUser ${email}`,
      );
      ids.set(email, data.user!.id);
    }
  } else if (missing.length) {
    throw new Error(`Missing test users (create them or pass --create-users): ${missing.join(", ")}`);
  }
  return ids;
}

/** A fresh client signed in as `email` (its own session, its own JWT). */
async function signIn(email: string): Promise<SupabaseClient> {
  const client = createClient(SUPABASE_URL, ANON_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  check(await client.auth.signInWithPassword({ email, password: PASSWORD }), `signIn ${email}`);
  return client;
}

// ---------------------------------------------------------------------------
// Setup helpers (service role)
// ---------------------------------------------------------------------------
async function applySnapshot(userId: string, expiresAt: string) {
  check(
    await admin.rpc("fn_rc_apply_snapshot", {
      p_user: userId,
      p_snap: {
        premium_expires_at: expiresAt,
        family_owner_expires_at: expiresAt,
        product_id: "nour_family_annual",
        store: "app_store",
        environment: "SANDBOX",
        period_type: "normal",
        will_renew: true,
      },
      p_event_id: `race_${crypto.randomUUID()}`,
      p_event_type: "TEST",
    }),
    "fn_rc_apply_snapshot",
  );
}

/** Active family_owner + a fresh group containing only the owner. */
async function freshOwnerGroup(ownerId: string): Promise<string> {
  // Dissolve any previous group, then expire → activate so the transition
  // (inactive → active) creates a brand new group via fn_family_ensure_group.
  check(await admin.from("family_groups").delete().eq("owner_id", ownerId), "delete group");
  await applySnapshot(ownerId, new Date(Date.now() - 60_000).toISOString());
  await applySnapshot(ownerId, new Date(Date.now() + 365 * 86_400_000).toISOString());
  const g = check(
    await admin.from("family_groups").select("id").eq("owner_id", ownerId).single(),
    "load group",
  ) as { id: string };
  return g.id;
}

async function resetUsers(userIds: string[]) {
  // Leave any group (plain delete: the users are not owners) and forget the
  // failed-attempt history so the rate limit can't interfere.
  check(await admin.from("family_members").delete().in("user_id", userIds).eq("role", "member"), "reset members");
  check(await admin.from("family_join_attempts").delete().in("user_id", userIds), "reset attempts");
}

async function memberCount(groupId: string): Promise<number> {
  const res = await admin.from("family_members").select("user_id", { count: "exact", head: true }).eq("group_id", groupId);
  if (res.error) throw new Error(JSON.stringify(res.error));
  return res.count ?? -1;
}

type JoinResult = { ok: boolean; error?: string } | null;

async function join(client: SupabaseClient, code: string): Promise<JoinResult | { ok: false; error: string }> {
  const res = await client.rpc("fn_family_join", { p_code: code });
  if (res.error) return { ok: false, error: `raised:${res.error.message}` };
  return res.data as JoinResult;
}

function tally(results: (JoinResult | { ok: false; error: string })[]) {
  const t: Record<string, number> = {};
  for (const r of results) {
    const k = r?.ok ? "ok" : (r?.error ?? "null");
    t[k] = (t[k] ?? 0) + 1;
  }
  return t;
}

// ---------------------------------------------------------------------------
// Scenarios
// ---------------------------------------------------------------------------
type Sessions = Map<string, SupabaseClient>;

async function scenarioLastSeat(ids: Map<string, string>, sessions: Sessions): Promise<boolean> {
  const ownerId = ids.get(OWNER_A)!;
  const fillerIds = FILLERS.map((e) => ids.get(e)!);
  const joinerIds = JOINERS.map((e) => ids.get(e)!);
  await resetUsers([...fillerIds, ...joinerIds]);
  const groupId = await freshOwnerGroup(ownerId);

  // 1 owner + 3 members = 4/5 → exactly 1 free seat.
  check(
    await admin.from("family_members").insert(fillerIds.map((u) => ({ group_id: groupId, user_id: u, role: "member" }))),
    "insert fillers",
  );
  // 10 valid pending codes (service role: the RPC would refuse > 1 here).
  const codes = Array.from({ length: 10 }, randomCode);
  check(
    await admin.from("family_invites").insert(codes.map((code) => ({ group_id: groupId, code, created_by: ownerId }))),
    "insert invites",
  );

  const clients = JOINERS.map((e) => sessions.get(e)!);
  const results = await Promise.all(clients.map((c, i) => join(c, codes[i])));
  const t = tally(results);
  const count = await memberCount(groupId);
  const pass = t.ok === 1 && t.family_full === 9 && count === 5;
  console.log(`Scenario 1 (10 codes, 1 free seat): ${JSON.stringify(t)}, members=${count} → ${pass ? "PASS" : "FAIL"}`);
  return pass;
}

async function scenarioSameUserTwoGroups(ids: Map<string, string>, sessions: Sessions, solo2: SupabaseClient): Promise<boolean> {
  const soloId = ids.get(SOLO)!;
  await resetUsers([soloId]);
  const groupA = await freshOwnerGroup(ids.get(OWNER_A)!);
  const groupB = await freshOwnerGroup(ids.get(OWNER_B)!);

  // Codes through the real owner RPC.
  const ownerA = sessions.get(OWNER_A)!;
  const ownerB = sessions.get(OWNER_B)!;
  const codeA = (check(await ownerA.rpc("fn_family_create_invite", { p_force_new: true }), "invite A") as { code: string }).code;
  const codeB = (check(await ownerB.rpc("fn_family_create_invite", { p_force_new: true }), "invite B") as { code: string }).code;

  // Two independent sessions of the same user, fired together.
  const s1 = sessions.get(SOLO)!;
  const s2 = solo2;
  const results = await Promise.all([join(s1, codeA), join(s2, codeB)]);
  const t = tally(results);

  const rows = check(await admin.from("family_members").select("group_id").eq("user_id", soloId), "solo rows") as {
    group_id: string;
  }[];
  const inOne = rows.length === 1 && [groupA, groupB].includes(rows[0].group_id);
  const pass = t.ok === 1 && t.already_in_family === 1 && inOne;
  console.log(`Scenario 2 (same user, 2 groups): ${JSON.stringify(t)}, memberships=${rows.length} → ${pass ? "PASS" : "FAIL"}`);
  return pass;
}

// ---------------------------------------------------------------------------
const ids = await resolveUserIds();
// Sign in once (sequentially, to stay under the auth rate limit) and reuse the
// sessions; access tokens last 1 h by default, far longer than a run.
const sessions: Sessions = new Map();
for (const email of [OWNER_A, OWNER_B, ...JOINERS, SOLO]) sessions.set(email, await signIn(email));
const solo2 = await signIn(SOLO);

let ok = true;
// Run each scenario a few times: a race that passes once can still be flaky.
for (let round = 1; round <= 3; round++) {
  console.log(`— round ${round}`);
  ok = (await scenarioLastSeat(ids, sessions)) && ok;
  ok = (await scenarioSameUserTwoGroups(ids, sessions, solo2)) && ok;
}
// Leave the test users clean (groups of the owners are kept for inspection).
await resetUsers([...FILLERS, ...JOINERS, SOLO].map((e) => ids.get(e)!));
console.log(ok ? "ALL PASS" : "FAILURES");
Deno.exit(ok ? 0 : 1);
