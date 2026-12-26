// support-message — in-app two-way support chat (Settings → "Message the team").
//
// Users chat with the team inside the app. Each user message triggers an email
// NOTIFICATION to the support inbox; the team then replies IN-APP by signing in
// to TaskEra with the support account (SUPPORT_ADMIN_EMAIL), which unlocks the
// team inbox. Users never receive emails.
//
// Thread identity:
//   • signed-in user → thread_key = auth user id (from JWT, body ignored)
//   • guest          → thread_key = 'g:<uuid>' generated on-device (unguessable)
//
// Actions (POST JSON { action, ... }):
//   send         { message, thread_key?, platform?, app_version? }
//   thread       { thread_key? }                    → caller's messages
//   admin_threads                                    → team inbox (admin only)
//   admin_thread { thread_key }                     → one conversation (admin)
//   admin_reply  { thread_key, message }            → team reply (admin)
//
// Deploy: verify_jwt = false (guests have no session; JWT is checked here).
// Secrets: RESEND_API_KEY, SUPPORT_TO / SUPPORT_ADMIN_EMAIL
//          (default taskera_support@port443.llc), SUPPORT_FROM (Resend sender).
import { isOAuthToken } from "../_shared/oauth.ts";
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

const GUEST_RE = /^g:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const MAX_PER_HOUR = 10;
const COLS = "id, sender, message, created_at";

const esc = (s: string) =>
  s.replace(/[&<>"']/g, (c) =>
    ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!)
  );

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (isOAuthToken(req.headers.get("Authorization"))) {
    return new Response("not allowed for connected apps", { status: 403 });
  }
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    const body = await req.json().catch(() => ({}));
    const action = String(body.action ?? "send");

    const admin = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );
    const db = admin.schema("taskera");
    const supportEmail = (Deno.env.get("SUPPORT_ADMIN_EMAIL") ?? "taskera_support@port443.llc").toLowerCase();

    // Caller identity (JWT verified here, never trusted from the body).
    let user: { id: string; email?: string; email_confirmed_at?: string } | null = null;
    const jwt = (req.headers.get("Authorization") ?? "").replace("Bearer ", "").trim();
    if (jwt) {
      const { data } = await admin.auth.getUser(jwt);
      if (data?.user) user = data.user;
    }
    const isAdmin = !!user && !!user.email_confirmed_at &&
      (user.email ?? "").toLowerCase() === supportEmail;

    const readMessage = () => {
      const m = String(body.message ?? "").trim();
      if (!m) throw new HttpError(400, "Message is empty");
      if (m.length > 4000) throw new HttpError(400, "Message is too long");
      return m;
    };

    // Caller's own thread key.
    const ownThread = (): string => {
      if (user) return user.id;
      const k = String(body.thread_key ?? "");
      if (!GUEST_RE.test(k)) throw new HttpError(400, "Missing conversation id");
      return k;
    };

    // ── Admin (team) actions ────────────────────────────────────────────────
    if (action.startsWith("admin_")) {
      if (!isAdmin) return json({ error: "Not authorized" }, 403);

      if (action === "admin_threads") {
        const { data, error } = await db.from("support_messages")
          .select("thread_key, email, sender, message, created_at, seen_by_team, platform, app_version")
          .order("created_at", { ascending: false })
          .limit(1000);
        if (error) return json({ error: error.message }, 500);
        const threads = new Map<string, Record<string, unknown>>();
        for (const r of data ?? []) {
          let t = threads.get(r.thread_key);
          if (!t) {
            t = {
              thread_key: r.thread_key, email: r.email, last_message: r.message,
              last_sender: r.sender, last_at: r.created_at, unread: 0,
              platform: r.platform, app_version: r.app_version,
            };
            threads.set(r.thread_key, t);
          }
          if (!t.email && r.email) t.email = r.email;
          if (r.sender === "user" && !r.seen_by_team) t.unread = (t.unread as number) + 1;
        }
        return json({ ok: true, threads: [...threads.values()] });
      }

      const key = String(body.thread_key ?? "");
      if (!key) return json({ error: "Missing thread_key" }, 400);

      if (action === "admin_thread") {
        const { data, error } = await db.from("support_messages").select(COLS)
          .eq("thread_key", key).order("created_at", { ascending: true });
        if (error) return json({ error: error.message }, 500);
        await db.from("support_messages").update({ seen_by_team: true })
          .eq("thread_key", key).eq("sender", "user").eq("seen_by_team", false);
        return json({ ok: true, messages: data });
      }

      if (action === "admin_reply") {
        const message = readMessage();
        const { data, error } = await db.from("support_messages")
          .insert({ thread_key: key, sender: "team", message, seen_by_team: true })
          .select(COLS).single();
        if (error) return json({ error: error.message }, 500);
        return json({ ok: true, message: data });
      }
      return json({ error: "Unknown action" }, 400);
    }

    // ── User actions ───────────────────────────────────────────────────────
    const threadKey = ownThread();

    if (action === "thread") {
      const { data, error } = await db.from("support_messages").select(COLS)
        .eq("thread_key", threadKey).order("created_at", { ascending: true });
      if (error) return json({ error: error.message }, 500);
      await db.from("support_messages").update({ seen_by_user: true })
        .eq("thread_key", threadKey).eq("sender", "team").eq("seen_by_user", false);
      return json({ ok: true, messages: data, is_admin: isAdmin });
    }

    if (action !== "send") return json({ error: "Unknown action" }, 400);

    const message = readMessage();
    const since = new Date(Date.now() - 60 * 60 * 1000).toISOString();
    const { count } = await db.from("support_messages")
      .select("id", { count: "exact", head: true })
      .eq("thread_key", threadKey).eq("sender", "user").gte("created_at", since);
    if ((count ?? 0) >= MAX_PER_HOUR) {
      return json({ error: "Too many messages — please try again later" }, 429);
    }

    const platform = String(body.platform ?? "").slice(0, 20);
    const appVersion = String(body.app_version ?? "").slice(0, 40);
    const { data: row, error: insErr } = await db.from("support_messages")
      .insert({
        thread_key: threadKey, sender: "user", message,
        user_id: user?.id ?? null, email: user?.email ?? null,
        platform, app_version: appVersion, seen_by_user: true,
      })
      .select(COLS).single();
    if (insErr) return json({ error: insErr.message }, 500);

    // Notify the team inbox only (no reply-to — the team answers in-app).
    const to = Deno.env.get("SUPPORT_TO") ?? supportEmail;
    const from = Deno.env.get("SUPPORT_FROM") ?? "TaskEra Support <support@port443.llc>";
    const who = user?.email ? `${user.email}` : "Guest user";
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
        subject: `[TaskEra Support] ${who}: ${preview}`,
        text:
          `${message}\n\n—\nFrom: ${who} · ${platform || "?"} · App ${appVersion || "?"}\n\n` +
          `Reply in the TaskEra app: sign in as ${supportEmail} → Settings → Message the team.`,
        html:
          `<div style="font-family:system-ui,sans-serif;font-size:14px;white-space:pre-wrap">${esc(message)}</div>` +
          `<hr><p style="font-family:system-ui,sans-serif;font-size:12px;color:#666">` +
          `From: ${esc(who)} · ${esc(platform || "?")} · App ${esc(appVersion || "?")}<br>` +
          `Reply in the TaskEra app: sign in as ${esc(supportEmail)} → Settings → Message the team.</p>`,
      }),
    });
    if (res.ok) {
      await db.from("support_messages").update({ emailed: true }).eq("id", row.id);
    } else {
      console.error("Resend failed", res.status, await res.text());
    }
    return json({ ok: true, message: row });
  } catch (err) {
    if (err instanceof HttpError) return json({ error: err.message }, err.status);
    return json({ error: String(err) }, 500);
  }
});

class HttpError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}
