-- 010_phase1_foundation.sql — Phase 1 server foundation. ADDITIVE / policy-only.
--
-- 1. sync_items.first_seen_at: server time an item was FIRST received. Unlike
--    updated_at (client clock) it cannot be backdated, and sync_push's
--    ON CONFLICT update never touches it. Progression / Reward Points
--    eligibility (Phases 2–4) must use this, not updated_at.
--    Existing rows get the migration time: they predate any reward program.
-- 2. feedback: the in-app "Report / Feedback" screen inserts here, but the
--    table never existed (every insert failed and fell back to email).
--    Insert-only for clients; user_id is forced to the caller.
-- 3. Legacy goal_*_links policies (used by pre-sync_items builds) only checked
--    goal ownership, so a user could link someone else's task/habit id.
--
-- Rollback:
--   alter table public.sync_items drop column first_seen_at;
--   drop table public.feedback;
--   (link policies: re-run the original create policy from 001 / taskera_schema.sql)

-- 1 ───────────────────────────────────────────────────────────────────────────
alter table public.sync_items
  add column if not exists first_seen_at timestamptz not null default now();

-- 2 ───────────────────────────────────────────────────────────────────────────
create table if not exists public.feedback (
  id          bigint generated always as identity primary key,
  user_id     uuid default auth.uid() references auth.users (id) on delete set null,
  type        text not null check (type in ('Bug', 'Feature')),
  area        text check (length(area) <= 100),
  message     text not null check (length(message) between 1 and 5000),
  user_email  text check (length(user_email) <= 320),
  app_version text check (length(app_version) <= 40),
  created_at  timestamptz not null default now()
);
alter table public.feedback enable row level security;
drop policy if exists "submit feedback" on public.feedback;
create policy "submit feedback" on public.feedback for insert to anon, authenticated
  with check (user_id is not distinct from (select auth.uid()));
revoke all on public.feedback from anon, authenticated;
grant insert (type, area, message, user_email, app_version) on public.feedback to anon, authenticated;

-- 3 ───────────────────────────────────────────────────────────────────────────
do $$
declare s text;
begin
  foreach s in array array['public', 'taskera'] loop
    if to_regclass(s || '.goal_task_links') is not null then
      execute format('drop policy if exists "own goal_task_links" on %I.goal_task_links', s);
      execute format($p$create policy "own goal_task_links" on %1$I.goal_task_links for all
        using (exists (select 1 from %1$I.goals g where g.id = goal_id and g.user_id = (select auth.uid())))
        with check (
          exists (select 1 from %1$I.goals g where g.id = goal_id and g.user_id = (select auth.uid()))
          and exists (select 1 from %1$I.tasks t where t.id = task_id and t.user_id = (select auth.uid()))
        )$p$, s);
    end if;
    if to_regclass(s || '.goal_habit_links') is not null then
      execute format('drop policy if exists "own goal_habit_links" on %I.goal_habit_links', s);
      execute format($p$create policy "own goal_habit_links" on %1$I.goal_habit_links for all
        using (exists (select 1 from %1$I.goals g where g.id = goal_id and g.user_id = (select auth.uid())))
        with check (
          exists (select 1 from %1$I.goals g where g.id = goal_id and g.user_id = (select auth.uid()))
          and exists (select 1 from %1$I.habits h where h.id = habit_id and h.user_id = (select auth.uid()))
        )$p$, s);
    end if;
  end loop;
end $$;
