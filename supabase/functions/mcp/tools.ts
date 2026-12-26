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
