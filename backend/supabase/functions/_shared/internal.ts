// Calls another edge function of this project with the internal key
// (send-push is never exposed to the app).
//
// Targets (send-push, process-push-outbox) are deployed with verify_jwt = false
// and authenticate with `x-internal-key` only. Never add an `Authorization`
// header here: with the new API keys (sb_publishable_ / sb_secret_) the gateway
// rejects a request whose `apikey` and `Authorization` carry different keys
// ("Conflicting API keys"), before the target function even runs.
export async function callInternal(name: string, payload: unknown): Promise<Response> {
  const base = Deno.env.get("SUPABASE_URL")!;
  const key = Deno.env.get("INTERNAL_FUNCTIONS_KEY") ?? "";
  const apikey = Deno.env.get("SUPABASE_ANON_KEY");
  return fetch(`${base}/functions/v1/${name}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "x-internal-key": key,
      ...(apikey ? { apikey } : {}),
    },
    body: JSON.stringify(payload),
  });
}
