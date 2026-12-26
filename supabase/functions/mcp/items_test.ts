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
