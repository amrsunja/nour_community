// =============================================================================
// Sign in with Apple REST helpers (token exchange + revocation).
// -----------------------------------------------------------------------------
// * clientSecret(): short-lived ES256 JWT signed with the .p8 key.
// * revokeAppleAccess(): authorization code → tokens → /auth/revoke.
// Secrets: APPLE_SIGN_IN_CLIENT_ID (the iOS bundle id: codes issued to the
// native app only work with it, not with a Services ID), APPLE_SIGN_IN_TEAM_ID,
// APPLE_SIGN_IN_KEY_ID, APPLE_SIGN_IN_PRIVATE_KEY (content of the .p8 file).
// Docs: https://developer.apple.com/documentation/signinwithapplerestapi
// Never log a code, a token or an Apple response body.
// =============================================================================

const APPLE_BASE = "https://appleid.apple.com";
const REQUEST_TIMEOUT_MS = 6_000;
const CLIENT_SECRET_TTL_S = 300;

export interface AppleConfig {
  clientId: string;
  teamId: string;
  keyId: string;
  privateKey: string;
}

export type AppleErrorKey =
  | "apple_not_configured"
  | "apple_unreachable"
  | "apple_code_rejected"
  | "apple_account_mismatch"
  | "apple_revoke_failed";

export class AppleError extends Error {
  constructor(public key: AppleErrorKey, public detail = "") {
    super(detail ? `${key} (${detail})` : key);
    this.name = "AppleError";
  }
}

/** Reads the secrets. A missing one throws `apple_not_configured`. */
export function appleConfig(env: (name: string) => string | undefined): AppleConfig {
  const read = (name: string): string => {
    const value = env(name)?.trim();
    if (!value) throw new AppleError("apple_not_configured", name);
    return value;
  };
  return {
    clientId: read("APPLE_SIGN_IN_CLIENT_ID"),
    teamId: read("APPLE_SIGN_IN_TEAM_ID"),
    keyId: read("APPLE_SIGN_IN_KEY_ID"),
    privateKey: read("APPLE_SIGN_IN_PRIVATE_KEY"),
  };
}

function b64url(data: ArrayBuffer | string): string {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : new Uint8Array(data);
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

/** Accepts real line breaks or the literal `\n` left by one-line secrets. */
function pemToDer(pem: string): ArrayBuffer {
  const body = pem.replace(/\\n/g, "\n").replace(/-----[A-Z ]+-----/g, "").replace(/\s+/g, "");
  const bin = atob(body);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out.buffer;
}

/** `client_secret` JWT expected by Apple (ES256, aud = appleid.apple.com). */
export async function clientSecret(config: AppleConfig, nowMs = Date.now()): Promise<string> {
  const now = Math.floor(nowMs / 1000);
  const header = b64url(JSON.stringify({ alg: "ES256", kid: config.keyId, typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: config.teamId,
    iat: now,
    exp: now + CLIENT_SECRET_TTL_S,
    aud: APPLE_BASE,
    sub: config.clientId,
  }));
  let key: CryptoKey;
  try {
    key = await crypto.subtle.importKey(
      "pkcs8",
      pemToDer(config.privateKey),
      { name: "ECDSA", namedCurve: "P-256" },
      false,
      ["sign"],
    );
  } catch {
    throw new AppleError("apple_not_configured", "invalid APPLE_SIGN_IN_PRIVATE_KEY");
  }
  const sig = await crypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" },
    key,
    new TextEncoder().encode(`${header}.${claims}`),
  );
  return `${header}.${claims}.${b64url(sig)}`;
}

/**
 * `sub` of an Apple id_token. The signature is not checked: use it only on a
 * token received directly from Apple's token endpoint over TLS.
 */
export function idTokenSubject(idToken: unknown): string | null {
  if (typeof idToken !== "string") return null;
  try {
    const part = idToken.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
    const sub = JSON.parse(atob(part)).sub;
    return typeof sub === "string" && sub ? sub : null;
  } catch {
    return null;
  }
}

async function post(path: string, form: Record<string, string>, fetchFn: typeof fetch): Promise<Response> {
  try {
    return await fetchFn(`${APPLE_BASE}${path}`, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams(form),
      signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
    });
  } catch {
    throw new AppleError("apple_unreachable", path);
  }
}

/** Status + Apple's short `error` code (e.g. invalid_grant). No user data. */
async function failure(res: Response): Promise<string> {
  const body = await res.json().catch(() => null);
  const code = typeof body?.error === "string" ? body.error.slice(0, 40) : "-";
  return `${res.status} ${code}`;
}

/**
 * Exchanges a fresh authorization `code`, then revokes the tokens, which ends
 * the user's Sign in with Apple authorization for the app.
 *
 * `appleUserId` is the Apple `sub` linked to the calling account: a code issued
 * for another Apple Account is refused and nothing is revoked.
 */
export async function revokeAppleAccess(
  params: { code: string; appleUserId: string },
  config: AppleConfig,
  fetchFn: typeof fetch = fetch,
): Promise<void> {
  const credentials = { client_id: config.clientId, client_secret: await clientSecret(config) };

  const exchange = await post("/auth/token", {
    ...credentials,
    code: params.code,
    grant_type: "authorization_code",
  }, fetchFn);
  if (!exchange.ok) {
    const key = exchange.status >= 500 ? "apple_unreachable" : "apple_code_rejected";
    throw new AppleError(key, await failure(exchange));
  }

  const tokens = await exchange.json().catch(() => null);
  if (idTokenSubject(tokens?.id_token) !== params.appleUserId) {
    throw new AppleError("apple_account_mismatch");
  }

  const hint = tokens.refresh_token ? "refresh_token" : "access_token";
  const token = tokens[hint];
  if (typeof token !== "string" || !token) throw new AppleError("apple_revoke_failed", "no token");

  // Apple answers 200 with an empty body, also for an already invalid token.
  const revoke = await post("/auth/revoke", { ...credentials, token, token_type_hint: hint }, fetchFn);
  if (!revoke.ok) throw new AppleError("apple_revoke_failed", await failure(revoke));
}
