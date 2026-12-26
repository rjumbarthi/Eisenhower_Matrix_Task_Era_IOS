# TaskEra AI Connector Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Signed-in users use their TaskEra data from Claude, ChatGPT, Cursor and other MCP clients.

**Architecture:** One MCP server as a Supabase Edge Function reads `sync_items` and writes through the existing `sync_push`. Supabase Auth is the OAuth 2.1 server; a database pre-request guard confines OAuth tokens. A static consent page lives on the website and the app gets a "Connect AI" screen.

**Tech Stack:** Deno edge function, `@modelcontextprotocol/server@^2`, `@supabase/server@^1`, `zod@^4`, Postgres, supabase-js, Flutter.

**Spec:** `docs/superpowers/specs/2026-12-26-ai-connector-design.md`

## Global Constraints

- All signed-in users, all plans. No delete, hard or soft.
- App ID stays `com.port443.kaal`. Project ref is the one in `lib/config/app_config.dart` (`AppConfig.supabaseUrl`).
- Writes go through `sync_push` only.
- Item data: column names, parents by uid, booleans 0/1, dates in epoch seconds.
- Commit to `main`. Add `[skip ci]` to commits that do not change the app.
- Migration is additive; its rollback is written in the file header.
- No Docker here: Deno tests run with `npx -y deno test`; SQL tests run against the project inside a block that always rolls back.

---

### Task 1: Confine OAuth tokens in the database

**Files:**
- Create: `supabase/migrations/040_oauth_client_lockdown.sql`
- Test: `supabase/tests/040_oauth_client_lockdown_test.sql`

**Interfaces:**
- Produces: `public.oauth_guard()`; OAuth tokens may only `GET /sync_items` and `POST /rpc/sync_push`, and may not set `deleted = true`.

- [ ] **Step 1: Check no pre-request hook exists yet**

Run in SQL editor: `select rolconfig from pg_roles where rolname = 'authenticator';`
Expected: no `pgrst.db_pre_request` entry. If there is one, stop and merge the two functions.

- [ ] **Step 2: Write the failing test**

```sql
-- 040: an OAuth (connected app) token reads and pushes sync_items, nothing else.
-- Rolls back. Expected: ERROR "ALL 040 CHECKS PASSED".
do $$
declare u uuid := gen_random_uuid();
  app text := json_build_object('sub', u, 'role', 'authenticated', 'client_id', 'c1')::text;
  me  text := json_build_object('sub', u, 'role', 'authenticated')::text;
  c record;
begin
  insert into auth.users (id, email) values (u, u || '@test.invalid');
  for c in select * from (values
      ('/sync_items','GET',true), ('/rpc/sync_push','POST',true),
      ('/sync_items','DELETE',false), ('/sync_items','PATCH',false),
      ('/profiles','GET',false), ('/rpc/anything','POST',false)) v(path, method, ok) loop
    perform set_config('request.jwt.claims', app, true),
            set_config('request.path', c.path, true), set_config('request.method', c.method, true);
    begin
      perform public.oauth_guard();
      if not c.ok then raise exception 'FAIL allowed % %', c.method, c.path; end if;
    exception when insufficient_privilege then
      if c.ok then raise exception 'FAIL refused % %', c.method, c.path; end if;
    end;
  end loop;
  -- normal app session is untouched
  perform set_config('request.jwt.claims', me, true), set_config('request.path', '/profiles', true);
  perform public.oauth_guard();

  perform set_config('request.jwt.claims', app, true);
  perform public.sync_push('[{"uid":"t040","kind":"notes","data":{"title":"a"},"updated_at":1}]');
  begin
    perform public.sync_push('[{"uid":"t040","kind":"notes","data":{},"updated_at":2,"deleted":true}]');
    raise exception 'FAIL soft delete allowed';
  exception when insufficient_privilege then null;
  end;
  raise exception 'ALL 040 CHECKS PASSED';
end $$;
```

- [ ] **Step 3: Run it**

Expected: ERROR `function public.oauth_guard() does not exist`.

- [ ] **Step 4: Write the migration**

```sql
-- 040: confine OAuth (connected AI app) tokens. They carry a client_id claim.
-- Allowed: read sync_items, write through sync_push, never delete.
-- App sessions have no client_id and are unaffected.
-- Rollback:
--   alter role authenticator reset pgrst.db_pre_request; notify pgrst, 'reload config';
--   drop trigger oauth_no_delete on public.sync_items;
--   drop function private.oauth_no_delete(), public.oauth_guard();
--   and drop every policy named no_oauth_clients.
begin;

create function public.oauth_guard() returns void
language plpgsql set search_path = '' as $$
declare
  claims jsonb := nullif(current_setting('request.jwt.claims', true), '')::jsonb;
  path text := current_setting('request.path', true);
  method text := current_setting('request.method', true);
begin
  if claims->>'client_id' is null then return; end if;
  if path = '/sync_items' and method in ('GET', 'HEAD') then return; end if;
  if path = '/rpc/sync_push' and method = 'POST' then return; end if;
  raise insufficient_privilege using message = 'not allowed for connected apps';
end $$;
grant execute on function public.oauth_guard() to anon, authenticated, service_role;

create function private.oauth_no_delete() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.deleted and (select auth.jwt()->>'client_id') is not null then
    raise insufficient_privilege using message = 'connected apps cannot delete';
  end if;
  return new;
end $$;
create trigger oauth_no_delete before insert or update on public.sync_items
  for each row execute function private.oauth_no_delete();

-- Realtime and Storage do not pass through the pre-request hook.
do $$
declare t record;
begin
  for t in select schemaname, tablename from pg_tables
           where (schemaname = 'public' and tablename <> 'sync_items')
              or (schemaname = 'storage' and tablename = 'objects') loop
    execute format(
      'create policy no_oauth_clients on %I.%I as restrictive for all to authenticated '
      'using ((select auth.jwt()->>''client_id'') is null) '
      'with check ((select auth.jwt()->>''client_id'') is null)', t.schemaname, t.tablename);
  end loop;
end $$;

alter role authenticator set pgrst.db_pre_request = 'public.oauth_guard';
notify pgrst, 'reload config';
commit;
```

- [ ] **Step 5: Apply, then run the test**

Expected: ERROR `ALL 040 CHECKS PASSED`.

- [ ] **Step 6: Confirm the app still syncs**

Sign in on a device, edit a task, check it appears on a second device. If it does not, run the rollback.

- [ ] **Step 7: Commit**

```bash
git add supabase/migrations/040_oauth_client_lockdown.sql supabase/tests/040_oauth_client_lockdown_test.sql
git commit -m "feat: confine connected-app tokens to synced items [skip ci]"
```

---

### Task 2: Edge functions refuse OAuth tokens

**Files:**
- Create: `supabase/functions/_shared/oauth.ts`, `supabase/functions/_shared/oauth_test.ts`
- Modify: `supabase/functions/{delete-account,ai-proxy,support-message,validate-purchase}/index.ts`

**Interfaces:**
- Produces: `isOAuthToken(authorization: string | null): boolean`

- [ ] **Step 1: Write the failing test**

```ts
import { isOAuthToken } from "./oauth.ts";

const jwt = (claims: object) =>
  "Bearer x." + btoa(JSON.stringify(claims)).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "") + ".y";

Deno.test("only tokens with client_id are OAuth tokens", () => {
  if (!isOAuthToken(jwt({ sub: "u", client_id: "c" }))) throw new Error("missed");
  if (isOAuthToken(jwt({ sub: "u" }))) throw new Error("app session flagged");
  if (isOAuthToken(null) || isOAuthToken("Bearer junk")) throw new Error("junk flagged");
});
```

- [ ] **Step 2:** `npx -y deno test supabase/functions/_shared/oauth_test.ts` — Expected: FAIL, module not found.

- [ ] **Step 3: Implement**

```ts
/** True for a token issued to a connected app. Decodes only; callers still verify the token. */
export function isOAuthToken(authorization: string | null): boolean {
  try {
    const part = (authorization ?? "").split(".")[1].replaceAll("-", "+").replaceAll("_", "/");
    return !!JSON.parse(atob(part)).client_id;
  } catch {
    return false;
  }
}
```

- [ ] **Step 4:** Run the test again — Expected: PASS.

- [ ] **Step 5: Use it in all four functions**

Add to each `index.ts`:

```ts
import { isOAuthToken } from "../_shared/oauth.ts";
```

and as the first statement after the `OPTIONS` check in its `Deno.serve` handler:

```ts
if (isOAuthToken(req.headers.get("Authorization"))) {
  return new Response("not allowed for connected apps", { status: 403 });
}
```

- [ ] **Step 6: Commit**

```bash
git add supabase/functions
git commit -m "feat: edge functions refuse connected-app tokens [skip ci]"
```

---

### Task 3: Item builders

**Files:**
- Create: `supabase/functions/mcp/items.ts`, `supabase/functions/mcp/items_test.ts`

**Interfaces:**
- Produces:
  - `type Kind = "tasks"|"subtasks"|"habits"|"goals"|"notes"|"calendar_events"`, `KINDS: Kind[]`
  - `type Fields = Record<string, unknown>`
  - `type Item = { uid: string; kind: string; data: Fields; updated_at: number; deleted: boolean }`
  - `createItem(kind: Kind, fields: Fields, now?: number): Item`
  - `updateItem(kind: Kind, uid: string, fields: Fields, now?: number): Item`
  - `completeItem(kind: Kind, uid: string, opts: {date?: string; utcOffsetMinutes?: number}, now?: number): Item`

- [ ] **Step 1: Write the failing tests**

```ts
import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import { completeItem, createItem, updateItem } from "./items.ts";

const NOW = 1_800_000_000_000;

Deno.test("new task carries required columns", () => {
  const t = createItem("tasks", { title: "Buy milk", due_date: "2026-01-02T00:00:00Z" }, NOW);
  assertEquals(t.uid.length, 32);
  assertEquals(t.data, { title: "Buy milk", quadrant: 0, due_date: 1767312000, created_at: 1800000000,
    labels: "AI", added_by_ai: 1 });
});

Deno.test("new goal and habit get every NOT NULL column", () => {
  const g = createItem("goals", { title: "Run" }, NOW).data;
  for (const c of ["emoji","emoji_bg","title","subtitle","accent_color_value","bar_color_value",
    "border_color_value","linked_label","dot_color_value"]) assertEquals(c in g, true, c);
  const h = createItem("habits", { name: "Read" }, NOW).data;
  for (const c of ["emoji","name","frequency_label","streak_label","streak_color_value",
    "accent_color_value"]) assertEquals(c in h, true, c);
});

Deno.test("subtasks need a parent; AI items are marked", () => {
  assertThrows(() => createItem("subtasks", { title: "a" }, NOW));
  assertEquals(createItem("subtasks", { title: "a", task_id: "t1" }, NOW).data.task_id, "t1");
  assertThrows(() => updateItem("subtasks", "s", { task_id: "t2" }, NOW));
  assertEquals(completeItem("subtasks", "s", {}, NOW).data, { is_done: 1 });
  assertEquals(createItem("tasks", { title: "a", labels: "work" }, NOW).data.labels, "work,AI");
  assertEquals(createItem("notes", { title: "a" }, NOW).data.ai_label, "✦ Added by AI");
});

Deno.test("unknown fields, missing title and bad values are refused", () => {
  assertThrows(() => createItem("tasks", { title: "a", id: 5 }, NOW));
  assertThrows(() => createItem("tasks", {}, NOW));
  assertThrows(() => createItem("tasks", { title: "a", quadrant: 9 }, NOW));
  assertThrows(() => updateItem("tasks", "u", {}, NOW));
});

Deno.test("update sends only changed fields", () => {
  assertEquals(updateItem("tasks", "u", { quadrant: 1 }, NOW).data, { quadrant: 1 });
});

Deno.test("completing", () => {
  assertEquals(completeItem("tasks", "u", {}, NOW).data, { is_done: 1, done_at: 1800000000 });
  const log = completeItem("habits", "h1", { date: "2026-01-02", utcOffsetMinutes: 330 }, NOW);
  assertEquals(log.uid, "habit_logs:h1|1767292200");
  assertEquals(log.data, { habit_id: "h1", log_date: 1767292200, is_skipped: 0 });
  assertEquals(completeItem("goals", "g", {}, NOW).data, { progress_pct: 1 });
  assertThrows(() => completeItem("notes", "n", {}, NOW));
  assertThrows(() => completeItem("habits", "h", {}, NOW));
});
```

- [ ] **Step 2:** `npx -y deno test supabase/functions/mcp/items_test.ts` — Expected: FAIL, module not found.

- [ ] **Step 3: Implement**

```ts
/** Builds sync_items payloads that the app can apply (lib/data/sync_store.dart). */
export type Kind = "tasks" | "subtasks" | "habits" | "goals" | "notes" | "calendar_events";
export const KINDS: Kind[] = ["tasks", "subtasks", "habits", "goals", "notes", "calendar_events"];
export type Fields = Record<string, unknown>;
export type Item = { uid: string; kind: string; data: Fields; updated_at: number; deleted: boolean };

type Check = (v: unknown) => unknown;
const fail = (m: string): never => { throw new Error(m); };
const text: Check = (v) => typeof v === "string" && v.length <= 100_000 ? v : fail("expected text");
const int = (min: number, max: number): Check => (v) =>
  Number.isInteger(v) && (v as number) >= min && (v as number) <= max ? v : fail(`expected ${min}-${max}`);
const fraction: Check = (v) => typeof v === "number" && v >= 0 && v <= 1 ? v : fail("expected 0-1");
const date: Check = (v) => {
  const ms = typeof v === "string" ? Date.parse(v) : NaN;
  return Number.isNaN(ms) ? fail("expected an ISO 8601 date") : Math.floor(ms / 1000);
};

/** Editable fields per kind. */
const FIELDS: Record<Kind, Record<string, Check>> = {
  tasks: { title: text, quadrant: int(0, 4), due_date: date, notes: text, labels: text },
  subtasks: { title: text, task_id: text }, // task_id: parent uid, set on create only
  habits: { name: text, emoji: text, frequency_label: text, duration_minutes: int(1, 1440),
    scheduled_time: int(0, 1439), quadrant: int(1, 4), notes: text },
  goals: { title: text, emoji: text, subtitle: text, deadline: date, progress_pct: fraction, notes: text },
  notes: { title: text, body: text },
  calendar_events: { title: text, subtitle: text, time_slot: text, event_date: date },
};

const BLUE = 0xFF0A84FF;
/** Columns without a database default, so a new row must carry them. */
const DEFAULTS: Record<Kind, Fields> = {
  tasks: { quadrant: 0 },
  subtasks: {},
  habits: { emoji: "✅", frequency_label: "Daily", streak_label: "🔥 0d",
    streak_color_value: 0xFFFF9F0A, accent_color_value: BLUE },
  goals: { emoji: "🎯", emoji_bg: "0x1F0A84FF", subtitle: "", accent_color_value: BLUE,
    bar_color_value: 0xE50A84FF, border_color_value: 0x330A84FF,
    linked_label: "LINKED TASKS · 0/0", dot_color_value: BLUE },
  notes: { time_label: "now" },
  calendar_events: { time_slot: "9 AM", color_value: BLUE },
};

export const titleField = (kind: Kind) => kind === "habits" ? "name" : "title";

function clean(kind: Kind, fields: Fields): Fields {
  const out: Fields = {};
  for (const [k, v] of Object.entries(fields)) {
    const check = Object.hasOwn(FIELDS[kind], k) ? FIELDS[kind][k] : fail(`unknown field: ${k}`);
    out[k] = check(v);
  }
  return out;
}

const item = (uid: string, kind: string, data: Fields, now: number): Item =>
  ({ uid, kind, data, updated_at: now, deleted: false });

export function createItem(kind: Kind, fields: Fields, now = Date.now()): Item {
  const data = { ...DEFAULTS[kind], ...clean(kind, fields) };
  if (!data[titleField(kind)]) fail(`${titleField(kind)} is required`);
  const secs = Math.floor(now / 1000);
  data.added_by_ai = 1;
  if (kind === "subtasks") {
    if (!data.task_id) fail("task_id is required");
  } else data.created_at = secs;
  if (kind === "tasks") data.labels = data.labels ? `${data.labels},AI` : "AI";
  if (kind === "notes") {
    data.updated_at = secs;
    data.ai_label = "✦ Added by AI";
  }
  return item(crypto.randomUUID().replaceAll("-", ""), kind, data, now);
}

export function updateItem(kind: Kind, uid: string, fields: Fields, now = Date.now()): Item {
  const data = clean(kind, fields);
  if (Object.keys(data).length === 0) fail("nothing to change");
  if (kind === "subtasks" && "task_id" in data) fail("a subtask cannot move");
  if (kind === "notes") data.updated_at = Math.floor(now / 1000);
  return item(uid, kind, data, now);
}

export function completeItem(
  kind: Kind, uid: string, opts: { date?: string; utcOffsetMinutes?: number }, now = Date.now(),
): Item {
  if (kind === "tasks") return item(uid, kind, { is_done: 1, done_at: Math.floor(now / 1000) }, now);
  if (kind === "subtasks") return item(uid, kind, { is_done: 1 }, now);
  if (kind === "goals") return item(uid, kind, { progress_pct: 1 }, now);
  if (kind === "habits") {
    const m = /^\d{4}-\d{2}-\d{2}$/.test(opts.date ?? "") ? Date.parse(opts.date!) : NaN;
    if (Number.isNaN(m) || opts.utcOffsetMinutes === undefined) {
      fail("habits need date (YYYY-MM-DD) and utc_offset_minutes");
    }
    const day = m / 1000 - opts.utcOffsetMinutes! * 60; // the user's local midnight
    return item(`habit_logs:${uid}|${day}`, "habit_logs", { habit_id: uid, log_date: day, is_skipped: 0 }, now);
  }
  return fail(`${kind} cannot be completed`);
}
```

- [ ] **Step 4:** Run the tests — Expected: 6 passed.

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/mcp
git commit -m "feat: build synced items for connected apps [skip ci]"
```

---

### Task 4: MCP server

**Files:**
- Create: `supabase/functions/mcp/tools.ts`, `supabase/functions/mcp/tools_test.ts`, `supabase/functions/mcp/index.ts`

**Interfaces:**
- Consumes: everything Task 3 produces.
- Produces:
  - `type Store = { rows(kind: string): Promise<Row[]>; row(uid: string): Promise<Row|null>; push(items: Item[]): Promise<void> }`
  - `type Row = { uid: string; kind: string; data: Fields }`
  - `ReadKind = Kind|"habit_logs"|"focus_sessions"`, `context(store)`, `list(store, kind: ReadKind, query?, limit?)`, `get(store, uid)`, `create(store, kind, fields)`, `update(store, kind, uid, fields)`, `complete(store, kind, uid, opts)`

- [ ] **Step 1: Write the failing tests**

```ts
import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import type { Item } from "./items.ts";
import { complete, context, create, list, type Row, type Store, update } from "./tools.ts";

function fake(rows: Row[]) {
  const pushed: Item[] = [];
  const store: Store = {
    rows: (k) => Promise.resolve(rows.filter((r) => r.kind === k)),
    row: (uid) => Promise.resolve(rows.find((r) => r.uid === uid) ?? null),
    push: (items) => { pushed.push(...items); return Promise.resolve(); },
  };
  return { store, pushed };
}
const rows = [
  { uid: "1", kind: "tasks", data: { title: "Buy milk" } },
  { uid: "2", kind: "tasks", data: { title: "Call bank", notes: "about MILK money" } },
  { uid: "3", kind: "tasks", data: { title: "Run" } },
];

Deno.test("list filters by text, ignoring case", async () => {
  assertEquals((await list(fake(rows).store, "tasks", "milk")).map((r) => r.uid), ["1", "2"]);
  assertEquals((await list(fake(rows).store, "tasks", undefined, 2)).length, 2);
});

Deno.test("create pushes one item", async () => {
  const f = fake([]);
  const made = await create(f.store, "tasks", { title: "x" });
  assertEquals(f.pushed.length, 1);
  assertEquals(made.uid, f.pushed[0].uid);
});

Deno.test("a subtask needs an existing task", async () => {
  const f = fake(rows);
  await assertRejects(() => create(f.store, "subtasks", { title: "x", task_id: "nope" }));
  await create(f.store, "subtasks", { title: "x", task_id: "1" });
  assertEquals(f.pushed.length, 1);
});

Deno.test("context is empty until the app publishes it", async () => {
  assertEquals(await context(fake([]).store), {});
  const c = { uid: "ai_context", kind: "ai_context", data: { utc_offset_minutes: 330 } };
  assertEquals(await context(fake([c]).store), { utc_offset_minutes: 330 });
});

Deno.test("update and complete refuse a missing item or wrong kind", async () => {
  const f = fake(rows);
  await assertRejects(() => update(f.store, "tasks", "nope", { title: "x" }));
  await assertRejects(() => complete(f.store, "goals", "1", {}));
  assertEquals(f.pushed.length, 0);
});
```

- [ ] **Step 2:** `npx -y deno test supabase/functions/mcp/tools_test.ts` — Expected: FAIL, module not found.

- [ ] **Step 3: Implement `tools.ts`**

```ts
import { completeItem, createItem, type Fields, type Item, type Kind, updateItem } from "./items.ts";

export type Row = { uid: string; kind: string; data: Fields };
export type Store = {
  rows(kind: string): Promise<Row[]>; // newest change first, deleted excluded
  row(uid: string): Promise<Row | null>;
  push(items: Item[]): Promise<void>;
};

export type ReadKind = Kind | "habit_logs" | "focus_sessions";

/** Quadrant names and time zone, published by the app (kind `ai_context`). */
export async function context(store: Store): Promise<Fields> {
  return (await store.row("ai_context"))?.data ?? {};
}

// ponytail: filters the newest 1000 rows in memory; move to SQL search if users outgrow that.
export async function list(store: Store, kind: ReadKind, query?: string, limit = 50): Promise<Row[]> {
  const q = query?.toLowerCase();
  const rows = await store.rows(kind);
  const hit = (r: Row) =>
    !q || ["title", "name", "notes", "body", "subtitle", "labels"]
      .some((k) => String(r.data[k] ?? "").toLowerCase().includes(q));
  return rows.filter(hit).slice(0, limit);
}

export async function get(store: Store, uid: string): Promise<Row> {
  const row = await store.row(uid);
  if (!row) throw new Error("no such item");
  return row;
}

async function existing(store: Store, kind: Kind, uid: string) {
  if ((await get(store, uid)).kind !== kind) throw new Error(`that item is not in ${kind}`);
}

export async function create(store: Store, kind: Kind, fields: Fields) {
  const item = createItem(kind, fields);
  if (kind === "subtasks") await existing(store, "tasks", String(item.data.task_id));
  await store.push([item]);
  return { uid: item.uid, kind, data: item.data };
}

export async function update(store: Store, kind: Kind, uid: string, fields: Fields) {
  await existing(store, kind, uid);
  await store.push([updateItem(kind, uid, fields)]);
  return await get(store, uid);
}

export async function complete(
  store: Store, kind: Kind, uid: string, opts: { date?: string; utcOffsetMinutes?: number },
) {
  await existing(store, kind, uid);
  const offset = opts.utcOffsetMinutes ?? (await context(store)).utc_offset_minutes as number | undefined;
  await store.push([completeItem(kind, uid, { ...opts, utcOffsetMinutes: offset })]);
  return { completed: uid };
}
```

- [ ] **Step 4:** Run the tests — Expected: 5 passed.

- [ ] **Step 5: Write `index.ts`**

```ts
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createMcpHandler, McpServer } from "npm:@modelcontextprotocol/server@^2.0.0";
import { pipeline } from "npm:@supabase/middleware@1";
import { withOAuthProtectedResource, withSupabase } from "npm:@supabase/server@1";
import { z } from "npm:zod@^4.3.6";
import { KINDS } from "./items.ts";
import { complete, context, create, get, list, type ReadKind, type Row, type Store, update } from "./tools.ts";

const kind = z.enum(KINDS as [typeof KINDS[number], ...typeof KINDS]);
const readKind = z.enum([...KINDS, "habit_logs", "focus_sessions"] as [string, ...string[]]);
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
  }, async (a) => text(await list(store, a.kind as ReadKind, a.query, a.limit)));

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
  (req: Request, { supabase }: { supabase: unknown }) =>
    createMcpHandler(() => server(storeFor(supabase))).fetch(req),
));
```

Search is the `query` argument of `list`, so no separate tool.

- [ ] **Step 6: Type-check**

Run: `npx -y deno check supabase/functions/mcp/index.ts`
Expected: no errors. If a library type differs, confirm the current API with Context7 before changing code.

- [ ] **Step 7: Commit**

```bash
git add supabase/functions/mcp
git commit -m "feat: TaskEra MCP server [skip ci]"
```

---

### Task 5: Consent page

**Files:** (repo `F:\Projects\kaal-site`, served at `https://apps.port443.llc`)
- Create: `kaal/connect/index.html`

**Interfaces:**
- Produces: `/kaal/connect/?authorization_id=…` (consent) and `/kaal/connect/` (manage and disconnect).

- [ ] **Step 1: Write the page.** Copy `supabaseUrl` and `supabaseAnonKey` from `lib/config/app_config.dart` into `URL_` and `KEY` (the anon key is public).

```html
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="no-referrer">
<title>Connect AI · TaskEra</title>
<link rel="stylesheet" href="../style.css">
</head>
<body>
<h1>Connect AI to TaskEra</h1>
<p id="msg">Loading…</p>

<form id="signin" hidden>
  <p>Sign in with your TaskEra account.</p>
  <input id="email" type="email" placeholder="Email" autocomplete="email" required>
  <input id="pass" type="password" placeholder="Password" autocomplete="current-password">
  <input id="code" inputmode="numeric" placeholder="Email code" hidden>
  <button type="submit">Sign in</button>
  <button type="button" id="otp">Email me a code</button>
  <button type="button" data-p="google">Google</button>
  <button type="button" data-p="apple">Apple</button>
</form>

<section id="consent" hidden>
  <p><strong id="app"></strong> wants to connect to your account <span id="who"></span>.</p>
  <p>It will be able to <strong>read, add, edit and complete</strong> your tasks, habits, goals,
  notes and calendar events. It cannot delete anything.</p>
  <p>That data is sent to <strong id="app2"></strong>, a third-party AI service, and handled under
  its own privacy policy. You will return to <code id="to"></code>.</p>
  <button id="allow">Allow</button> <button id="deny">Cancel</button>
</section>

<section id="manage" hidden>
  <h2>Connected apps</h2>
  <ul id="grants"></ul>
  <button id="out">Sign out</button>
</section>

<script type="module">
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
const URL_ = "https://dutlcoxtxmnqektttffg.supabase.co";
const KEY = "PASTE supabaseAnonKey FROM app_config.dart";
const sb = createClient(URL_, KEY);
const $ = (id) => document.getElementById(id);
const id = new URLSearchParams(location.search).get("authorization_id");
const show = (el, text = "") => {
  for (const s of ["signin", "consent", "manage"]) $(s).hidden = s !== el;
  $("msg").textContent = text;
};
const check = ({ data, error }) => { if (error) { $("msg").textContent = error.message; throw error; } return data; };

async function start() {
  const { data: { session } } = await sb.auth.getSession();
  if (!session) return show("signin");
  if (!id) return grants();
  const d = check(await sb.auth.oauth.getAuthorizationDetails(id));
  if (!d.authorization_id) return location.replace(d.redirect_url);
  $("app").textContent = $("app2").textContent = d.client.name;
  $("who").textContent = session.user.email;
  $("to").textContent = new URL(d.redirect_uri).host || d.redirect_uri;
  show("consent");
}

async function grants() {
  const list = check(await sb.auth.oauth.listGrants());
  $("grants").replaceChildren(...list.map((g) => {
    const li = document.createElement("li"), b = document.createElement("button");
    b.textContent = "Disconnect";
    b.onclick = async () => { check(await sb.auth.oauth.revokeGrant({ clientId: g.client.id })); grants(); };
    li.append(g.client.name + " ", b);
    return li;
  }));
  show("manage", list.length ? "" : "No apps connected.");
}

$("allow").onclick = async () => location.replace(check(await sb.auth.oauth.approveAuthorization(id)).redirect_url);
$("deny").onclick = async () => location.replace(check(await sb.auth.oauth.denyAuthorization(id)).redirect_url);
$("out").onclick = async () => { await sb.auth.signOut(); start(); };

$("signin").onsubmit = async (e) => {
  e.preventDefault();
  const email = $("email").value;
  check($("code").hidden
    ? await sb.auth.signInWithPassword({ email, password: $("pass").value })
    : await sb.auth.verifyOtp({ email, token: $("code").value, type: "email" }));
  start();
};
$("otp").onclick = async () => {
  if (!$("email").reportValidity()) return;
  check(await sb.auth.signInWithOtp({ email: $("email").value, options: { shouldCreateUser: false } }));
  $("code").hidden = false;
  $("msg").textContent = "Enter the code from your email, then Sign in.";
};
for (const b of document.querySelectorAll("[data-p]")) {
  b.onclick = () => sb.auth.signInWithOAuth({ provider: b.dataset.p, options: { redirectTo: location.href } });
}
start();
</script>
</body>
</html>
```

- [ ] **Step 2: Check it locally**

Run `npx -y serve .` in `F:\Projects\kaal-site`, open `/kaal/connect/`. Expected: sign-in form; signing in shows "No apps connected."

- [ ] **Step 3: Commit and push** (publishing to the live site: ask the user first)

```bash
git add kaal/connect/index.html
git commit -m "Add TaskEra Connect AI consent page"
git push
```

---

### Task 6: "Connect AI" screen in the app

**Files:**
- Create: `lib/screens/settings/connect_ai_screen.dart`, `test/connect_ai_screen_test.dart`
- Modify: `lib/routing/routes.dart`, `lib/routing/app_router.dart`, `lib/screens/settings/settings_screen.dart` (the `_NavRow` list with Student Mode), `lib/l10n/ui_strings.dart`

**Interfaces:**
- Produces: `ConnectAiScreen`, `KaalRoutes.connectAi = '/settings/connectai'`, pref key `connect_ai_agreed`.

- [ ] **Step 1: Write the failing test**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/l10n/app_l10n.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/screens/settings/connect_ai_screen.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:kaal_app/theme/kaal_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('server address is hidden until the user agrees', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        builder: (context, child) => AppL10n(
          strings: const AppStrings(0),
          child: KaalTheme(data: KaalThemeData.fromMode(KaalThemeMode.glass), child: child!),
        ),
        home: const ConnectAiScreen(),
      ),
    ));
    await tester.pump();
    expect(find.textContaining('/functions/v1/mcp'), findsNothing);
    await tester.tap(find.text('I agree'));
    await tester.pump();
    expect(find.textContaining('/functions/v1/mcp'), findsOneWidget);
    expect(prefs.getBool('connect_ai_agreed'), true);
  });
}
```

- [ ] **Step 2:** `flutter test test/connect_ai_screen_test.dart` — Expected: FAIL, file not found.

- [ ] **Step 3: Write the screen**

```dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_config.dart';
import '../../l10n/now.dart';
import '../../settings/kaal_settings.dart';
import '../../settings/prefs_provider.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/add_back_button.dart';
import '../../widgets/kaal_top_bar.dart';
import '../../widgets/wallpaper_background.dart';

/// Gives the address an AI app connects to, after the user accepts that their
/// data goes to that third party.
class ConnectAiScreen extends ConsumerStatefulWidget {
  const ConnectAiScreen({super.key});

  @override
  ConsumerState<ConnectAiScreen> createState() => _ConnectAiScreenState();
}

class _ConnectAiScreenState extends ConsumerState<ConnectAiScreen> {
  static const _key = 'connect_ai_agreed';
  static const _url = '${AppConfig.supabaseUrl}/functions/v1/mcp';
  static const _manage = 'https://apps.port443.llc/kaal/connect/';

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final prefs = ref.watch(sharedPreferencesProvider);
    final agreed = prefs.getBool(_key) ?? false;
    final body = TextStyle(
        fontFamily: KaalTheme.of(context).fontFamily, fontSize: 14, height: 1.5, color: colors.ink2);

    Widget button(String label, VoidCallback onTap) => GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.symmetric(vertical: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.surf2,
              border: Border.all(color: colors.bdr0),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(label, style: body.copyWith(color: colors.ink, fontWeight: FontWeight.w600)),
          ),
        );

    return Stack(children: [
      Positioned.fill(
          child: WallpaperBackground(wallpaper: ref.watch(kaalSettingsProvider).wallpaper)),
      Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KaalTopBar(
            title: trNow('Connect AI'),
            leading: AddBackButton(onTap: () => Navigator.of(context).pop()),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
              Text(trNow('Use TaskEra from Claude, ChatGPT and other AI apps.'), style: body),
              const SizedBox(height: 8),
              Text(
                  trNow('The AI app you connect can read, add and edit your tasks, habits, goals, '
                      'notes and events. That data goes to its provider, a third party. It cannot delete.'),
                  style: body),
              if (!agreed)
                button(trNow('I agree'), () async {
                  await prefs.setBool(_key, true);
                  if (mounted) setState(() {});
                })
              else ...[
                const SizedBox(height: 12),
                Text(trNow('Add this address as a custom connector in your AI app, then sign in and tap Allow.'),
                    style: body),
                const SizedBox(height: 8),
                SelectableText(_url, style: body.copyWith(color: colors.ink)),
                button(trNow('Copy address'),
                    () => Clipboard.setData(const ClipboardData(text: _url))),
                button(trNow('Manage connected apps'),
                    () => launchUrl(Uri.parse(_manage), mode: LaunchMode.externalApplication)),
              ],
            ]),
          ),
        ]),
      ),
    ]);
  }
}
```

If `KaalTopBar` requires `subtitle` or `actions`, pass `trNow('Claude · ChatGPT · Cursor')` and `const []`.

- [ ] **Step 4: Add route and row**

`routes.dart`, after `messages`:

```dart
  static const connectAi    = '/settings/connectai';
```

`app_router.dart`, beside the `studentmode` route (import the screen):

```dart
GoRoute(path: 'connectai', pageBuilder: (c, s) => slideRightPage(child: const ConnectAiScreen(), state: s)),
```

`settings_screen.dart`, after the Student Mode `_NavRow`:

```dart
          Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
          _NavRow(label: trNow('Connect AI'), right: '›', rightColor: colors.ink3,
              colors: colors, onTap: () => context.push(KaalRoutes.connectAi)),
```

- [ ] **Step 5: Translate.** Add the seven new strings (`Connect AI`, `Use TaskEra from…`, `The AI app you connect…`, `I agree` if absent, `Add this address…`, `Copy address`, `Manage connected apps`) to `uiStrings` in `lib/l10n/ui_strings.dart`, ten values each in the order of the `"Cancel"` entry: ja, de, ko, fr, zh, es, pt, it, nl, ar.

- [ ] **Step 6:** `flutter analyze` and `flutter test` — Expected: no new issues, all pass.

- [ ] **Step 7: Commit**

```bash
git add lib test/connect_ai_screen_test.dart
git commit -m "feat: Connect AI settings screen"
```

---

### Task 6b: App publishes quadrant names and time zone

**Files:**
- Create: `lib/services/ai_context.dart`, `test/ai_context_test.dart`
- Modify: `lib/services/sync_service.dart` (`_loop`)

Upload only when the context changed: an upload wakes realtime, which syncs again (the code in `lib/services/ai_context.dart` is authoritative).

**Interfaces:**
- Consumes: pref `connect_ai_agreed` (Task 6), `kaal.quadNames` (`kaal_settings.dart`).
- Produces: `Map<String, dynamic>? aiContextItem(SharedPreferences prefs, int offsetMinutes, int nowMs)`; a `sync_items` row with uid and kind `ai_context`. The app's pull ignores this kind.

- [ ] **Step 1: Write the failing test**

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/services/ai_context.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('published only after consent', () async {
    SharedPreferences.setMockInitialValues({
      'kaal.quadNames': ['Now', 'Plan', 'Pass', 'Drop'],
    });
    final prefs = await SharedPreferences.getInstance();
    expect(aiContextItem(prefs, 330, 5), isNull);
    await prefs.setBool('connect_ai_agreed', true);
    expect(aiContextItem(prefs, 330, 5)!['data'], {
      'quadrant_names': ['Now', 'Plan', 'Pass', 'Drop'],
      'utc_offset_minutes': 330,
    });
  });
}
```

- [ ] **Step 2:** `flutter test test/ai_context_test.dart` — Expected: FAIL, file not found.

- [ ] **Step 3: Implement**

```dart
import 'package:shared_preferences/shared_preferences.dart';

/// What a connected AI app needs to know about this user; null without consent.
/// Empty quadrant names mean the app's defaults.
Map<String, dynamic>? aiContextItem(SharedPreferences prefs, int offsetMinutes, int nowMs) {
  if (prefs.getBool('connect_ai_agreed') != true) return null;
  return {
    'uid': 'ai_context',
    'kind': 'ai_context',
    'data': {
      'quadrant_names': prefs.getStringList('kaal.quadNames') ?? const ['', '', '', ''],
      'utc_offset_minutes': offsetMinutes,
    },
    'updated_at': nowMs,
    'deleted': false,
  };
}
```

In `sync_service.dart`, import it and `package:shared_preferences/shared_preferences.dart`, and add after `await _push(owner);`:

```dart
        final now = DateTime.now();
        final ai = aiContextItem(await SharedPreferences.getInstance(),
            now.timeZoneOffset.inMinutes, now.millisecondsSinceEpoch);
        if (ai != null && _uid == owner) {
          await _client.rpc('sync_push', params: {'items': [ai]});
        }
```

In `connect_ai_screen.dart`, after `setBool(_key, true)`, call `ref.read(syncServiceProvider).syncAll();` in the button's handler only if `Supabase.instance.client.auth.currentUser != null`.

- [ ] **Step 4:** `flutter test` — Expected: all pass.

- [ ] **Step 5: Commit** (`feat: share quadrant names and time zone with connected apps`)

---

### Task 7: Privacy policy

**Files:**
- Modify: `F:\Projects\kaal-site\kaal\privacy\index.html`, `lib/screens/legal_screen.dart` (privacy sections)

- [ ] **Step 1: Add this section to both**

Title: `Connected AI apps (optional)`
Body: `If you connect an AI app (for example Claude or ChatGPT), it can read, add and edit your tasks, habits, goals, notes and calendar events. What it reads is sent to that provider and handled under its privacy policy. It can also read habit history and focus sessions, and receives your quadrant names and time zone. It cannot delete data. Nothing is shared until you agree and tap Allow, and you can disconnect at any time.`

- [ ] **Step 2: Commit both repos** (`docs: privacy covers connected AI apps`); push the site only with the user's OK.

---

### Task 8: Go live and verify

- [ ] **Step 1: Dashboard settings** (user)
  - Authentication → URL Configuration: note the current Site URL, set it to `https://apps.port443.llc`; add `https://apps.port443.llc/kaal/connect/**` to Redirect URLs; keep every existing entry. If anything live relies on the old Site URL, say so before changing.
  - Authentication → OAuth Server: enable; authorization path `/kaal/connect/`; allow dynamic registration.
  - JWT signing keys are already ES256; nothing to do.

- [ ] **Step 2: Deploy**

```bash
supabase functions deploy mcp --no-verify-jwt --project-ref dutlcoxtxmnqektttffg
for f in delete-account ai-proxy support-message validate-purchase; do
  supabase functions deploy $f --project-ref dutlcoxtxmnqektttffg
done
```

Before deploying a function, check how it is currently deployed (`supabase functions list`) and keep its JWT setting.

- [ ] **Step 3: Discovery**

```bash
curl -si -X POST https://dutlcoxtxmnqektttffg.supabase.co/functions/v1/mcp
```

Expected: `401` with `www-authenticate: Bearer resource_metadata=…`.

- [ ] **Step 4: MCP Inspector** with a test account: `npx -y @modelcontextprotocol/inspector`, connect, Allow, run `create` for each kind, then confirm each appears in the app and an app edit shows in `list`.

- [ ] **Step 5: Attack check** with the Inspector's access token. Each must fail:

```bash
B=https://dutlcoxtxmnqektttffg.supabase.co
curl -X DELETE "$B/rest/v1/sync_items?uid=eq.x" -H "apikey: $ANON" -H "Authorization: Bearer $T"
curl "$B/rest/v1/profiles" -H "apikey: $ANON" -H "Authorization: Bearer $T"
curl -X POST "$B/functions/v1/delete-account" -H "Authorization: Bearer $T"
curl -X PUT "$B/auth/v1/user" -H "apikey: $ANON" -H "Authorization: Bearer $T" -H "Content-Type: application/json" -d '{"data":{"probe":1}}'
```

The last one is decided by Supabase Auth, not by this plan. If it returns 200, a connected app could change account details: stop, do not announce the connector, and tell the user.

- [ ] **Step 6: Claude and ChatGPT:** add the address as a custom connector in each, Allow, create a task, disconnect from `/kaal/connect/`, confirm access stops (within the token's lifetime, up to 1 hour).

- [ ] **Step 7: Store forms** (user): review App Store privacy labels and Play Data safety. Then release the app build.
