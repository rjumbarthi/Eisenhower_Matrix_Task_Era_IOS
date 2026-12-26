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
