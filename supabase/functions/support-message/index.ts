// support-message
// Settings → "Message the team". Stores a one-way support message and emails it
// to the team via Resend with reply_to = the user's email, so the team simply
// hits Reply in their inbox. Users never see replies in-app.
//
// Signed-in users: email is taken from their JWT (body email ignored).
// Local-only (guest) users: must supply a valid email in the body.
//
// Deploy with:  supabase functions deploy support-message --no-verify-jwt
// (guests have no session; we verify the JWT ourselves when one is present.)
//
// Secrets: RESEND_API_KEY (required), SUPPORT_TO (default taskera_support@port443.llc),
//          SUPPORT_FROM (a Resend-verified sender, default "TaskEra Support <support@port443.llc>").
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
const MAX_PER_HOUR = 10;

const esc = (s: string) =>
  s.replace(/[&<>"']/g, (c) =>
    ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!)
  );

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    const body = await req.json().catch(() => ({}));
    const message = String(body.message ?? "").trim();
    const platform = String(body.platform ?? "").slice(0, 20);
    const appVersion = String(body.app_version ?? "").slice(0, 40);
    if (!message) return json({ error: "Message is empty" }, 400);
    if (message.length > 4000) return json({ error: "Message is too long" }, 400);

    const admin = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );

    // Prefer the authenticated user's identity; fall back to guest email.
    let userId: string | null = null;
    let email = "";
    const jwt = (req.headers.get("Authorization") ?? "").replace("Bearer ", "").trim();
    if (jwt) {
      const { data } = await admin.auth.getUser(jwt);
      if (data?.user) {
        userId = data.user.id;
        email = data.user.email ?? "";
      }
    }
    if (!email) email = String(body.email ?? "").trim().toLowerCase();
    if (!EMAIL_RE.test(email) || email.length > 254) {
      return json({ error: "A valid email is required so we can reply" }, 400);
    }

    const db = admin.schema("taskera");

    // Basic abuse guard.
    const since = new Date(Date.now() - 60 * 60 * 1000).toISOString();
    const { count } = await db
      .from("support_messages")
      .select("id", { count: "exact", head: true })
      .eq("email", email)
      .gte("created_at", since);
    if ((count ?? 0) >= MAX_PER_HOUR) {
      return json({ error: "Too many messages — please try again later" }, 429);
    }

    const { data: row, error: insErr } = await db
      .from("support_messages")
      .insert({ user_id: userId, email, message, platform, app_version: appVersion })
      .select("id")
      .single();
    if (insErr) return json({ error: insErr.message }, 500);

    const to = Deno.env.get("SUPPORT_TO") ?? "taskera_support@port443.llc";
    const from = Deno.env.get("SUPPORT_FROM") ?? "TaskEra Support <support@port443.llc>";
    const preview = message.length > 60 ? `${message.slice(0, 60)}…` : message;

    const res = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${Deno.env.get("RESEND_API_KEY")}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        from,
        to: [to],
        reply_to: email,
        subject: `[TaskEra Support #${row.id}] ${preview}`,
        text:
          `${message}\n\n—\nFrom: ${email}${userId ? ` (user ${userId})` : " (guest)"}\n` +
          `Platform: ${platform || "?"} · App ${appVersion || "?"}\n\nReply to this email to answer the user.`,
        html:
          `<div style="font-family:system-ui,sans-serif;font-size:14px;white-space:pre-wrap">${esc(message)}</div>` +
          `<hr><p style="font-family:system-ui,sans-serif;font-size:12px;color:#666">` +
          `From: ${esc(email)}${userId ? ` (user ${esc(userId)})` : " (guest)"}<br>` +
          `Platform: ${esc(platform || "?")} · App ${esc(appVersion || "?")}<br>` +
          `Reply to this email to answer the user.</p>`,
      }),
    });

    if (!res.ok) {
      // Message is saved; team can still see it in the table.
      console.error("Resend failed", res.status, await res.text());
      return json({ ok: true, id: row.id, emailed: false });
    }
    await db.from("support_messages").update({ emailed: true }).eq("id", row.id);
    return json({ ok: true, id: row.id, emailed: true });
  } catch (err) {
    return json({ error: String(err) }, 500);
  }
});
