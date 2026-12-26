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
