// =============================================================================
// revoke-apple-token Edge Function
// -----------------------------------------------------------------------------
// Called by the iOS app right before `delete_account()` when the account uses
// Sign in with Apple (App Store guideline 5.1.1(v)). The app re-runs the Apple
// authorization to get a fresh single-use code, so no Apple token is stored.
//   * user comes ONLY from the JWT (never from the body)
//   * the code must belong to the Apple identity linked to that user
//   * this function never deletes anything; the app deletes the account
//     whatever the answer is
//
// Payload: { authorizationCode: string }
// Answer:  { revoked: true } or { error: <snake_case key> }
// Deploy JWT-verified (default): supabase functions deploy revoke-apple-token
// =============================================================================

import { AppleError, type AppleErrorKey, appleConfig, revokeAppleAccess } from "../_shared/apple.ts";
import { corsHeaders } from "../_shared/cors.ts";
import { jsonResponse } from "../_shared/errors.ts";
import { idPrefix } from "../_shared/revenuecat.ts";
import { userClient } from "../_shared/supabase.ts";

const MAX_CODE_LENGTH = 2048;

const STATUS: Record<AppleErrorKey, number> = {
  apple_not_configured: 503,
  apple_unreachable: 502,
  apple_code_rejected: 400,
  apple_account_mismatch: 403,
  apple_revoke_failed: 502,
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return jsonResponse({ error: "method_not_allowed" }, 405);

  const { data: auth, error: authErr } = await userClient(req.headers.get("Authorization")).auth.getUser();
  if (authErr || !auth?.user) return jsonResponse({ error: "unauthorized" }, 401);

  const identity = auth.user.identities?.find((i) => i.provider === "apple");
  const appleUserId = identity?.identity_data?.sub ?? identity?.id;
  if (!appleUserId) return jsonResponse({ error: "apple_not_linked" }, 409);

  const body = await req.json().catch(() => null);
  const code = body?.authorizationCode;
  if (typeof code !== "string" || !code || code.length > MAX_CODE_LENGTH) {
    return jsonResponse({ error: "invalid_payload" }, 400);
  }

  try {
    await revokeAppleAccess({ code, appleUserId }, appleConfig((name) => Deno.env.get(name)));
    return jsonResponse({ revoked: true });
  } catch (e) {
    const known = e instanceof AppleError;
    console.error(`[revoke-apple-token] ${idPrefix(auth.user.id)} failed: ${known ? e.message : "error"}`);
    if (!known) return jsonResponse({ error: "internal_error" }, 500);
    return jsonResponse({ error: e.key }, STATUS[e.key]);
  }
});
