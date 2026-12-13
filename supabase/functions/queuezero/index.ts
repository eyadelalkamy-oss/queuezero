// Sends FCM push notifications to the first three people in a queue.
// Called by the queue_moved database trigger (supabase/push.sql).
//
// It needs no caller check: it takes only a place id, reads everything else
// from the database, and sends each message at most once per ticket.
//
// Secret required: FIREBASE_SERVICE_ACCOUNT = full service account JSON.
import { createClient } from "npm:@supabase/supabase-js@2";
import { importPKCS8, SignJWT } from "npm:jose@5";

const account = JSON.parse(Deno.env.get("FIREBASE_SERVICE_ACCOUNT") ?? "{}");
const keys = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
const db = createClient(
  Deno.env.get("SUPABASE_URL")!,
  keys.default ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

let cached = { token: "", expires: 0 };

async function googleToken(): Promise<string> {
  if (cached.expires > Date.now()) return cached.token;
  const assertion = await new SignJWT({
    scope: "https://www.googleapis.com/auth/firebase.messaging",
  })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(account.client_email)
    .setAudience("https://oauth2.googleapis.com/token")
    .setIssuedAt()
    .setExpirationTime("1h")
    .sign(await importPKCS8(account.private_key, "RS256"));
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!res.ok) throw new Error(`Google sign-in failed (${res.status})`);
  const json = await res.json();
  cached = { token: json.access_token, expires: Date.now() + 50 * 60_000 };
  return cached.token;
}

async function send(token: string, placeId: string, place: string, position: number) {
  const res = await fetch(
    `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${await googleToken()}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        message: {
          // The phone's Firebase Installation ID.
          fid: token,
          notification: position === 1
            ? {
              title: "It's your turn!",
              body: `You are now number 1 at ${place}. Please proceed.`,
            }
            : {
              title: "Your turn is near",
              body: `You are number ${position} at ${place}`,
            },
          data: { placeId },
          android: {
            priority: "HIGH",
            notification: { channel_id: "queue", tag: placeId },
          },
        },
      }),
    },
  );
  if (res.ok) return true;
  const error = await res.text();
  console.error("FCM error", res.status, error);
  // The app was uninstalled or the token expired.
  if (error.includes("UNREGISTERED")) {
    await db.from("push_tokens").delete().eq("token", token);
  }
  return false;
}

async function notify(placeId: string): Promise<number> {
  const { data: tickets, error } = await db.from("tickets")
    .select("user_id, notified").eq("place_id", placeId)
    .order("joined_at").order("user_id").limit(3);
  if (error) throw error;
  if (!tickets.length) return 0;

  const { data: place } = await db.from("places")
    .select("name").eq("id", placeId).maybeSingle();
  const { data: tokens } = await db.from("push_tokens")
    .select("user_id, token").in("user_id", tickets.map((t) => t.user_id));

  let sent = 0;
  for (const [i, ticket] of tickets.entries()) {
    const stage = i === 0 ? "turn" : "near";
    const token = tokens?.find((t) => t.user_id === ticket.user_id)?.token;
    if (!token || ticket.notified === stage || ticket.notified === "turn") continue;

    // Mark first, so two requests at the same moment cannot both send.
    const allowed = stage === "turn"
      ? "notified.is.null,notified.eq.near"
      : "notified.is.null";
    const { data: claimed, error: e } = await db.from("tickets")
      .update({ notified: stage }).eq("place_id", placeId)
      .eq("user_id", ticket.user_id).or(allowed).select("user_id");
    if (e) throw e;
    if (claimed.length && await send(token, placeId, place?.name ?? "your place", i + 1)) sent++;
  }
  return sent;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return Response.json({ error: "Use POST" }, { status: 405 });
  if (!account.project_id) {
    return Response.json({ error: "FIREBASE_SERVICE_ACCOUNT is not set" }, { status: 500 });
  }
  const { placeId } = await req.json().catch(() => ({}));
  if (typeof placeId !== "string" || !/^(node|way|relation)_\d+$/.test(placeId)) {
    return Response.json({ error: "Invalid place" }, { status: 400 });
  }
  try {
    return Response.json({ sent: await notify(placeId) });
  } catch (e) {
    console.error(e);
    return Response.json({ error: "Something went wrong on the server" }, { status: 500 });
  }
});
