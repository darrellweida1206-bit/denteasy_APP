// Test the real function handler with local transport doubles only.
import assert from "node:assert/strict";
let handler: (r: Request) => Promise<Response>;
Object.defineProperty(Deno, "serve", {
  value: (f: typeof handler) => {
    handler = f;
  },
});
for (
  const [k, v] of Object.entries({
    VISIT_WORKER_SECRET: "local-secret",
    SUPABASE_URL: "http://127.0.0.1:10001",
    SUPABASE_SERVICE_ROLE_KEY: "fake-local-service",
    RESEND_API_KEY: "fake-local-email",
    VISIT_FROM_EMAIL: "demo@example.invalid",
  })
) Deno.env.set(k, v);
const privateKey = await crypto.subtle.generateKey(
  {
    name: "RSASSA-PKCS1-v1_5",
    modulusLength: 2048,
    publicExponent: new Uint8Array([1, 0, 1]),
    hash: "SHA-256",
  },
  true,
  ["sign", "verify"],
);
const der = await crypto.subtle.exportKey("pkcs8", privateKey.privateKey);
Deno.env.set(
  "FCM_SERVICE_ACCOUNT",
  JSON.stringify({
    project_id: "test",
    client_email: "demo@example.invalid",
    private_key: "-----BEGIN PRIVATE KEY-----\n" +
      btoa(String.fromCharCode(...new Uint8Array(der))) +
      "\n-----END PRIVATE KEY-----",
  }),
);
const status: string[] = [];
const queue = ["push", "push", "email", "email"];
let attempts = 0, emails = 0;
globalThis.fetch = async (input, init) => {
  const req = new Request(input, init), url = new URL(req.url);
  if (url.host === "127.0.0.1:10001") {
    const rpc = url.pathname.split("/").pop();
    if (rpc === "prepare_visit_reminders") {
      return new Response(null, { status: 204 });
    }
    if (rpc === "claim_visit_delivery") {
      const ch = queue.shift();
      return Response.json(
        ch
          ? {
            id: 1,
            notice: "evt",
            claim: "test",
            destination: ch === "email"
              ? "fixture@example.invalid"
              : "demo-token",
            channel: ch,
          }
          : null,
      );
    }
    if (rpc === "finish_visit_delivery") {
      status.push((await req.json()).p_result);
      return new Response(null, { status: 204 });
    }
  }
  if (url.host === "oauth2.googleapis.com") {
    return Response.json({ access_token: "test" });
  }
  if (url.host === "fcm.googleapis.com") {
    const body = await req.json();
    assert.deepEqual(body.message.data, { notice_id: "evt" });
    return ++attempts === 1
      ? Response.json({ name: "test" })
      : Response.json({ error: { details: [{ errorCode: "UNREGISTERED" }] } }, {
        status: 404,
      });
  }
  if (url.host === "api.resend.com") {
    assert.equal(req.headers.get("Idempotency-Key"), "visit-evt");
    return ++emails === 1
      ? Response.json({ id: "test" })
      : new Response(null, { status: 429 });
  }
  throw new Error("Unexpected test URL");
};
await import("../supabase/functions/visit-delivery/index.ts");
const req = (key: string) =>
  new Request("http://localhost/function", {
    method: "POST",
    headers: { "x-worker-secret": key },
  });
assert.equal((await handler!(req("wrong"))).status, 403);
assert.equal((await handler!(req("local-secret"))).status, 204);
assert.deepEqual(status, ["sent", "expired", "sent", "retry"]);
console.log(
  "PASS worker local transport: authorization, Google JWT, FCM success/expired token, Resend success/rate-limit retry. No network sends.",
);
