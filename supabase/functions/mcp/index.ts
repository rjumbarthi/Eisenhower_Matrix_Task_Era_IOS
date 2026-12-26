import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createMcpHandler, McpServer } from "npm:@modelcontextprotocol/server@^2.0.0";
import { pipeline } from "npm:@supabase/middleware@1";
import { withOAuthProtectedResource, withSupabase } from "npm:@supabase/server@1";
import { z } from "npm:zod@^4.3.6";
import { KINDS } from "./items.ts";
import { complete, context, create, get, list, type ReadKind, type Row, type Store, update } from "./tools.ts";

const kind = z.enum(KINDS as [typeof KINDS[number], ...typeof KINDS]);
const readKind = z.enum([...KINDS, "habit_logs", "focus_sessions"] as unknown as [ReadKind, ...ReadKind[]]);
const fields = z.record(z.string(), z.unknown()).describe(
  "subtasks: title, task_id (parent task uid). tasks: title, quadrant 0-4 (0 inbox, 1 urgent+important, 2 important, 3 urgent, 4 neither), " +
    "due_date, notes, labels (comma separated). habits: name, emoji, frequency_label, " +
    "duration_minutes, scheduled_time (minutes after midnight), quadrant 1-4, notes. " +
    "goals: title, emoji, subtitle, deadline, progress_pct 0-1, notes. notes: title, body. " +
    "calendar_events: title, subtitle, time_slot (like '9 AM'), event_date. Dates are ISO 8601.",
);

// deno-lint-ignore no-explicit-any
function storeFor(db: any): Store {
  const run = async (q: PromiseLike<{ data: unknown; error: { message: string } | null }>) => {
    const { data, error } = await q;
    if (error) throw new Error(error.message);
    return data;
  };
  const select = () => db.from("sync_items").select("uid,kind,data").eq("deleted", false);
  return {
    rows: async (k) => await run(select().eq("kind", k).order("seq", { ascending: false }).limit(1000)) as Row[],
    row: async (uid) => await run(select().eq("uid", uid).maybeSingle()) as Row | null,
    push: async (items) => { await run(db.rpc("sync_push", { items })); },
  };
}

const text = (v: unknown) => ({ content: [{ type: "text" as const, text: JSON.stringify(v) }] });

function server(store: Store) {
  const s = new McpServer({ name: "TaskEra", version: "1.0.0" });
  const read = { readOnlyHint: true };
  const write = { readOnlyHint: false, destructiveHint: false };

  s.registerTool("context", {
    description: "The user's quadrant names (1-4) and UTC offset in minutes. Read this first.",
    inputSchema: z.object({}),
    annotations: read,
  }, async () => text(await context(store)));

  s.registerTool("list", {
    description: "List or search the user's TaskEra items of one kind, newest change first. " +
      "habit_logs (habit history) and focus_sessions are read-only.",
    inputSchema: z.object({ kind: readKind, query: z.string().optional(), limit: z.number().int().min(1).max(200).optional() }),
    annotations: read,
  }, async (a) => text(await list(store, a.kind, a.query, a.limit)));

  s.registerTool("get", {
    description: "Get one TaskEra item by uid.",
    inputSchema: z.object({ uid: z.string() }),
    annotations: read,
  }, async (a) => text(await get(store, a.uid)));

  s.registerTool("create", {
    description: "Create a TaskEra item.",
    inputSchema: z.object({ kind, fields }),
    annotations: write,
  }, async (a) => text(await create(store, a.kind, a.fields)));

  s.registerTool("update", {
    description: "Change fields of a TaskEra item.",
    inputSchema: z.object({ kind, uid: z.string(), fields }),
    annotations: write,
  }, async (a) => text(await update(store, a.kind, a.uid, a.fields)));

  s.registerTool("complete", {
    description: "Mark a task, subtask or goal done, or check in a habit for one day.",
    inputSchema: z.object({
      kind, uid: z.string(),
      date: z.string().optional().describe("habits: the user's local day, YYYY-MM-DD"),
      utc_offset_minutes: z.number().int().min(-840).max(840).optional()
        .describe("habits: the user's UTC offset in minutes"),
    }),
    annotations: write,
  }, async (a) => text(await complete(store, a.kind, a.uid, { date: a.date, utcOffsetMinutes: a.utc_offset_minutes })));

  return s;
}

Deno.serve(pipeline(
  [withOAuthProtectedResource(), withSupabase({ auth: "user" })],
  (req, { supabase }) =>
    createMcpHandler(() => server(storeFor(supabase))).fetch(req),
));
