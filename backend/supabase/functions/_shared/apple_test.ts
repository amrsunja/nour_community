// deno test backend/supabase/functions/_shared/apple_test.ts
// Uses a throwaway P-256 key and a fake fetch: Apple is never called.
import { assert, assertEquals, assertRejects, assertThrows } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { type AppleConfig, appleConfig, AppleError, clientSecret, idTokenSubject, revokeAppleAccess } from "./apple.ts";

const APPLE_USER = "001234.abcdef.0123";

function b64url(value: unknown): string {
  return btoa(JSON.stringify(value)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

const idToken = (sub: string) => `${b64url({ alg: "RS256" })}.${b64url({ sub })}.signature`;

function fromB64url(value: string): Uint8Array {
  return Uint8Array.from(atob(value.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));
}

async function testKey(): Promise<{ config: AppleConfig; publicKey: CryptoKey }> {
  const pair = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const der = new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
  const pem = `-----BEGIN PRIVATE KEY-----\n${btoa(String.fromCharCode(...der))}\n-----END PRIVATE KEY-----`;
  return {
    config: { clientId: "com.example.app", teamId: "TEAM123456", keyId: "KEY1234567", privateKey: pem },
    publicKey: pair.publicKey,
  };
}

/** Answers each Apple path with the given response and records the forms. */
function fakeApple(answers: Record<string, () => Response>) {
  const calls: { path: string; form: Record<string, string> }[] = [];
  const fetchFn = ((url: string, init: RequestInit) => {
    const path = new URL(url).pathname;
    calls.push({ path, form: Object.fromEntries(init.body as URLSearchParams) });
    return Promise.resolve().then(() => answers[path]());
  }) as unknown as typeof fetch;
  return { calls, fetchFn };
}

const json = (body: unknown, status = 200) => () => new Response(JSON.stringify(body), { status });
const empty = () => new Response(null, { status: 200 });

async function failsWith(key: string, answers: Record<string, () => Response>) {
  const { config } = await testKey();
  const apple = fakeApple(answers);
  const error = await assertRejects(
    () => revokeAppleAccess({ code: "secret-code", appleUserId: APPLE_USER }, config, apple.fetchFn),
    AppleError,
  );
  assertEquals(error.key, key);
  assert(!error.message.includes("secret-code"));
  return apple.calls.map((c) => c.path);
}

Deno.test("appleConfig: reads the four secrets, names the missing one", () => {
  const env: Record<string, string> = {
    APPLE_SIGN_IN_CLIENT_ID: "com.example.app",
    APPLE_SIGN_IN_TEAM_ID: " TEAM123456 ",
    APPLE_SIGN_IN_KEY_ID: "KEY1234567",
    APPLE_SIGN_IN_PRIVATE_KEY: "pem",
  };
  assertEquals(appleConfig((n) => env[n]).teamId, "TEAM123456");
  env.APPLE_SIGN_IN_KEY_ID = "";
  const error = assertThrows(() => appleConfig((n) => env[n]), AppleError);
  assertEquals(error.key, "apple_not_configured");
  assertEquals(error.detail, "APPLE_SIGN_IN_KEY_ID");
});

Deno.test("clientSecret: ES256 JWT with the claims Apple expects", async () => {
  const { config, publicKey } = await testKey();
  const [header, claims, signature] = (await clientSecret(config, 1_800_000_000_000)).split(".");
  const decode = (part: string) => JSON.parse(new TextDecoder().decode(fromB64url(part)));

  assertEquals(decode(header), { alg: "ES256", kid: "KEY1234567", typ: "JWT" });
  assertEquals(decode(claims), {
    iss: "TEAM123456",
    iat: 1_800_000_000,
    exp: 1_800_000_300,
    aud: "https://appleid.apple.com",
    sub: "com.example.app",
  });
  assert(
    await crypto.subtle.verify(
      { name: "ECDSA", hash: "SHA-256" },
      publicKey,
      fromB64url(signature) as BufferSource,
      new TextEncoder().encode(`${header}.${claims}`),
    ),
  );
});

Deno.test("clientSecret: accepts a one-line key with literal \\n", async () => {
  const { config } = await testKey();
  await clientSecret({ ...config, privateKey: config.privateKey.replace(/\n/g, "\\n") });
});

Deno.test("clientSecret: an unreadable key is a configuration error", async () => {
  const { config } = await testKey();
  const error = await assertRejects(() => clientSecret({ ...config, privateKey: "nope" }), AppleError);
  assertEquals(error.key, "apple_not_configured");
});

Deno.test("idTokenSubject: reads sub, null on anything else", () => {
  assertEquals(idTokenSubject(idToken(APPLE_USER)), APPLE_USER);
  assertEquals(idTokenSubject("not-a-jwt"), null);
  assertEquals(idTokenSubject(undefined), null);
});

Deno.test("revoke: exchanges the code, then revokes the refresh token", async () => {
  const { config } = await testKey();
  const apple = fakeApple({
    "/auth/token": json({ refresh_token: "r1", access_token: "a1", id_token: idToken(APPLE_USER) }),
    "/auth/revoke": empty,
  });
  await revokeAppleAccess({ code: "c1", appleUserId: APPLE_USER }, config, apple.fetchFn);

  assertEquals(apple.calls.map((c) => c.path), ["/auth/token", "/auth/revoke"]);
  const [exchange, revoke] = apple.calls.map((c) => c.form);
  assertEquals(exchange.code, "c1");
  assertEquals(exchange.grant_type, "authorization_code");
  assertEquals(exchange.client_id, "com.example.app");
  assertEquals(revoke.token, "r1");
  assertEquals(revoke.token_type_hint, "refresh_token");
  assertEquals(revoke.client_id, "com.example.app");
});

Deno.test("revoke: falls back to the access token", async () => {
  const { config } = await testKey();
  const apple = fakeApple({
    "/auth/token": json({ access_token: "a1", id_token: idToken(APPLE_USER) }),
    "/auth/revoke": empty,
  });
  await revokeAppleAccess({ code: "c1", appleUserId: APPLE_USER }, config, apple.fetchFn);
  assertEquals(apple.calls[1].form.token, "a1");
  assertEquals(apple.calls[1].form.token_type_hint, "access_token");
});

Deno.test("revoke: a code of another Apple Account revokes nothing", async () => {
  const paths = await failsWith("apple_account_mismatch", {
    "/auth/token": json({ refresh_token: "r1", id_token: idToken("someone.else") }),
    "/auth/revoke": empty,
  });
  assertEquals(paths, ["/auth/token"]);
});

Deno.test("revoke: Apple errors map to stable keys", async () => {
  await failsWith("apple_code_rejected", { "/auth/token": json({ error: "invalid_grant" }, 400) });
  await failsWith("apple_unreachable", { "/auth/token": () => new Response("oops", { status: 503 }) });
  await failsWith("apple_unreachable", {
    "/auth/token": () => {
      throw new TypeError("network");
    },
  });
  await failsWith("apple_revoke_failed", {
    "/auth/token": json({ refresh_token: "r1", id_token: idToken(APPLE_USER) }),
    "/auth/revoke": json({ error: "invalid_client" }, 400),
  });
});
