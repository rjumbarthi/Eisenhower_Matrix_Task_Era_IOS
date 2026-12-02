-- Device-independent sync. ADDITIVE ONLY: no existing table is altered, so
-- installed app versions keep working. Rollback:
--   drop function public.sync_push(jsonb); drop table public.sync_items;
--   drop sequence public.sync_items_seq;
begin;

create sequence public.sync_items_seq;

create table public.sync_items (
  user_id    uuid    not null references auth.users(id) on delete cascade,
  uid        text    not null check (length(uid) between 1 and 400),
  kind       text    not null check (length(kind) between 1 and 60),
  data       jsonb   not null default '{}'::jsonb check (octet_length(data::text) < 1000000),
  updated_at bigint  not null,                  -- client edit time, ms since epoch
  deleted    boolean not null default false,
  seq        bigint  not null default nextval('public.sync_items_seq'),
  primary key (user_id, uid)
);
create index sync_items_user_seq on public.sync_items (user_id, seq);

alter table public.sync_items enable row level security;
create policy "own sync_items" on public.sync_items for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
revoke all on public.sync_items from anon;
grant select, insert, update, delete on public.sync_items to authenticated;
grant usage on sequence public.sync_items_seq to authenticated;

-- Last write wins per item. Fields the sender doesn't know about are kept.
create function public.sync_push(items jsonb) returns void
language plpgsql security invoker set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  -- One writer per user, so seq order equals commit order and a pull cursor
  -- can never step over a row that is still being committed.
  perform pg_advisory_xact_lock(hashtextextended(me::text, 8));
  insert into public.sync_items as s (user_id, uid, kind, data, updated_at, deleted)
  select me, i->>'uid', i->>'kind', coalesce(i->'data', '{}'::jsonb),
         least((i->>'updated_at')::bigint, (extract(epoch from now()) * 1000)::bigint),
         coalesce((i->>'deleted')::boolean, false)
  from jsonb_array_elements(items) i
  on conflict (user_id, uid) do update set
    data = s.data || excluded.data, updated_at = excluded.updated_at,
    deleted = excluded.deleted, seq = nextval('public.sync_items_seq')
  where excluded.updated_at >= s.updated_at;
end $$;
revoke all on function public.sync_push(jsonb) from public, anon;
grant execute on function public.sync_push(jsonb) to authenticated;

alter publication supabase_realtime add table public.sync_items;

-- Copy what the old sync stored. updated_at = 1 so any device's copy wins.
insert into public.sync_items (user_id, uid, kind, data, updated_at)
select user_id, 'legacy-tasks-' || id, 'tasks', jsonb_strip_nulls(jsonb_build_object(
  'title', title, 'quadrant', quadrant, 'due_date', extract(epoch from due_date)::bigint,
  'due_label', due_label, 'is_overdue', is_overdue::int, 'has_ai', has_ai::int,
  'urgency_score', urgency_score, 'recurrence_label', recurrence_label,
  'has_pomodoro', has_pomodoro::int, 'is_done', is_done::int,
  'done_at', extract(epoch from done_at)::bigint, 'sort_order', sort_order,
  'created_at', extract(epoch from created_at)::bigint, 'labels', labels)), 1 from public.tasks
union all
select user_id, 'legacy-habits-' || id, 'habits', jsonb_strip_nulls(jsonb_build_object(
  'emoji', emoji, 'name', name, 'frequency_label', frequency_label,
  'duration_minutes', duration_minutes, 'scheduled_time', scheduled_time, 'quadrant', quadrant,
  'streak_label', streak_label, 'streak_color_value', streak_color_value,
  'accent_color_value', accent_color_value, 'weekly_filled_count', weekly_filled_count,
  'sub_label', sub_label, 'notes', notes,
  'created_at', extract(epoch from created_at)::bigint)), 1 from public.habits
union all
select user_id, 'legacy-goals-' || id, 'goals', jsonb_strip_nulls(jsonb_build_object(
  'emoji', emoji, 'emoji_bg', emoji_bg, 'title', title, 'subtitle', subtitle,
  'progress_pct', progress_pct, 'accent_color_value', accent_color_value,
  'bar_color_value', bar_color_value, 'border_color_value', border_color_value,
  'linked_label', linked_label, 'link_type', link_type, 'dot_color_value', dot_color_value,
  'notes', notes, 'created_at', extract(epoch from created_at)::bigint)), 1 from public.goals
union all
select user_id, 'legacy-notes-' || id, 'notes', jsonb_strip_nulls(jsonb_build_object(
  'title', title, 'body', body, 'is_pinned', is_pinned::int, 'ai_label', ai_label,
  'time_label', time_label, 'created_at', extract(epoch from created_at)::bigint,
  'updated_at', extract(epoch from updated_at)::bigint)), 1 from public.notes
union all
select user_id, 'legacy-calendar_events-' || id, 'calendar_events', jsonb_strip_nulls(jsonb_build_object(
  'title', title, 'subtitle', subtitle, 'time_slot', time_slot, 'color_value', color_value,
  'is_overdue', is_overdue::int, 'is_invite', is_invite::int,
  'event_date', extract(epoch from event_date)::bigint,
  'created_at', extract(epoch from created_at)::bigint)), 1 from public.calendar_events;

commit;
