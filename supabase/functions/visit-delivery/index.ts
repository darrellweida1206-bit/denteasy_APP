// Invoked by a trusted scheduler. No credentials or delivery destinations in logs.
import { createClient } from "npm:@supabase/supabase-js@2.89.0";
import { importPKCS8, SignJWT } from "npm:jose@6.1.0";

const env = (name: string) => Deno.env.get(name) ?? "";
const title = "Ada pembaruan reservasi DentEasy";

async function firebaseAccess(
  account: { client_email: string; private_key: string },
) {
  const endpoint = "https://oauth2.googleapis.com/token";
  const key = await importPKCS8(account.private_key, "RS256");
  const jwt = await new SignJWT({
    scope: "https://www.googleapis.com/auth/firebase.messaging",
  })
    .setProtectedHeader({ alg: "RS256" }).setIssuer(account.client_email)
    .setAudience(endpoint).setIssuedAt().setExpirationTime("50m").sign(key);
  const response = await fetch(endpoint, {
    method: "POST",
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
    signal: AbortSignal.timeout(10000),
  });
  if (!response.ok) throw new Error("Firebase authentication failed");
  return (await response.json()).access_token as string;
}
Deno.serve(async (req) => {
  if (
    req.method !== "POST" || !env("VISIT_WORKER_SECRET") ||
    req.headers.get("x-worker-secret") !== env("VISIT_WORKER_SECRET")
  ) return new Response(null, { status: 403 });
  const db = createClient(
    env("SUPABASE_URL"),
    env("SUPABASE_SERVICE_ROLE_KEY"),
  );
  const rpc = async (name: string, args = {}) => {
    const { data, error } = await db.rpc(name, args);
    if (error) throw new Error("Database worker failed");
    return data;
  };
  await rpc("prepare_visit_reminders");
  const account = env("FCM_SERVICE_ACCOUNT")
    ? JSON.parse(env("FCM_SERVICE_ACCOUNT"))
    : null;
  const email = Boolean(env("RESEND_API_KEY") && env("VISIT_FROM_EMAIL"));
  let access = "";
  for (let i = 0; i < 20; i++) {
    const job = await rpc("claim_visit_delivery", {
      p_push: Boolean(account),
      p_email: email,
    });
    if (!job) break;
    if (job.skip) continue;
    let result = "retry";
    try {
      if (job.channel === "push") {
        access ||= await firebaseAccess(account);
        const res = await fetch(
          "https://fcm.googleapis.com/v1/projects/" +
            encodeURIComponent(account.project_id) + "/messages:send",
          {
            method: "POST",
            headers: {
              Authorization: "Bearer " + access,
              "Content-Type": "application/json",
            },
            body: JSON.stringify({
              message: {
                token: job.destination,
                notification: {
                  title,
                  body: "Buka DentEasy untuk melihat detail.",
                },
                data: { notice_id: job.notice },
                android: {
                  notification: { channel_id: "visits", tag: job.notice },
                },
              },
            }),
            signal: AbortSignal.timeout(10000),
          },
        );
        if (res.ok) result = "sent";
        else if (
          (await res.json()).error?.details?.some((d: { errorCode?: string }) =>
            d.errorCode === "UNREGISTERED"
          )
        ) result = "expired";
      } else {
        const res = await fetch("https://api.resend.com/emails", {
          method: "POST",
          headers: {
            Authorization: "Bearer " + env("RESEND_API_KEY"),
            "Content-Type": "application/json",
            "Idempotency-Key": "visit-" + job.notice,
          },
          body: JSON.stringify({
            from: env("VISIT_FROM_EMAIL"),
            to: [job.destination],
            subject: title,
            text:
              "Ada pembaruan terkait kunjungan Anda. Buka kotak notifikasi DentEasy untuk melihat detail.",
          }),
          signal: AbortSignal.timeout(10000),
        });
        if (res.ok) result = "sent";
      }
    } catch {
      result = "retry";
    }
    await rpc("finish_visit_delivery", {
      p_id: job.id,
      p_claim: job.claim,
      p_result: result,
    });
  }
  return new Response(null, { status: 204 });
});
