-- 025: Reward Points retired; challenge rewards pay XP (owner decision 2026-12-11).
--
-- * Challenges (017) keep their rules and rp_ledger bookkeeping (rp_credit
--   needs it to pay only the difference between tiers), but every positive
--   rp_ledger row is now mirrored 1:1 into xp_ledger as event 'bonus'
--   (source_uid 'rp:<ledger id>', so it can never double-pay).
-- * Existing RP balances move into XP once: +XP 'bonus' row, then an rp_ledger
--   'converted' row zeroes user_rp. Audited.
-- * user_skill_xp leaves 'bonus' out: skill bars show activity XP only.
--
-- Rollback:
--   drop trigger rp_mirror_xp on public.rp_ledger; drop function private.rp_mirror_xp();
--   (bonus XP already paid stays; remove with private.xp_adjust if needed)
--   re-run the 023 user_skill_xp view; delete from public.xp_rules where rule_id = 'bonus';

insert into public.xp_rules (rule_id, event, points, daily_cap, active)
values ('bonus', 'bonus', 0, null, false)          -- never awarded by the sync trigger
on conflict (rule_id) do nothing;

create or replace view public.user_skill_xp with (security_invoker = true) as
select user_id,
       case rule_id
         when 'task_done_q2'  then 'planning'
         when 'habit_checkin' then 'consistency'
         when 'focus_minute'  then 'focus'
         when 'goal_complete' then 'achievement'
         else 'execution'
       end as skill,
       sum(points)::bigint as xp
  from public.xp_ledger
 where event not in ('redeem', 'adjust', 'bonus')
 group by 1, 2;

create function private.rp_mirror_xp() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.delta <= 0 then return null; end if;
  insert into public.xp_ledger (user_id, event, rule_id, source_uid, points)
  values (new.user_id, 'bonus', 'bonus', 'rp:' || new.id, new.delta)
  on conflict (user_id, event, source_uid) do nothing;
  if found then
    insert into public.user_xp (user_id, total_xp) values (new.user_id, new.delta)
    on conflict (user_id) do update
      set total_xp = public.user_xp.total_xp + excluded.total_xp, updated_at = now();
  end if;
  return null;
end $$;

revoke all on function private.rp_mirror_xp() from public, anon, authenticated;

-- One-time conversion of balances (before the trigger: its rows are negative anyway).
do $$
declare r record;
begin
  for r in select user_id, balance from public.user_rp where balance > 0 loop
    insert into public.xp_ledger (user_id, event, rule_id, source_uid, points)
    values (r.user_id, 'bonus', 'bonus', 'rp:convert', r.balance);
    insert into public.user_xp (user_id, total_xp) values (r.user_id, r.balance)
    on conflict (user_id) do update
      set total_xp = public.user_xp.total_xp + excluded.total_xp, updated_at = now();
    insert into public.rp_ledger (user_id, delta, reason, idempotency_key, details)
    values (r.user_id, -r.balance, 'converted', 'convert:rp-to-xp',
            jsonb_build_object('xp', r.balance));
    update public.user_rp set balance = 0, updated_at = now() where user_id = r.user_id;
    insert into public.audit_log (actor, actor_role, tbl, op, row_key, new_row, note)
    values (auth.uid(), private.audit_actor_role(), 'user_rp', 'rp_to_xp', r.user_id::text,
            jsonb_build_object('xp', r.balance), 'RP retired into XP (025)');
  end loop;
end $$;

create trigger rp_mirror_xp after insert on public.rp_ledger
  for each row execute function private.rp_mirror_xp();
