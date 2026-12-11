-- 027: one currency, Coins (owner decision 2026-12-11; rpg-scoring-design.md).
-- The level comes from lifetime Coins earned, so spending never lowers it.
-- * user_xp.lifetime_xp: every ledger row except spends ('redeem', later 'shop').
--   Kept by one trigger on xp_ledger, so every award path (xp_award, xp_adjust,
--   rp_mirror_xp) is covered without touching them.
-- * user_xp.total_xp stays the spendable balance. Table names stay (internal).
--
-- Rollback: drop trigger xp_lifetime on public.xp_ledger;
--           drop function private.xp_lifetime(); alter table public.user_xp drop column lifetime_xp;

alter table public.user_xp add column lifetime_xp bigint not null default 0;

update public.user_xp u set lifetime_xp = coalesce((
  select sum(points) from public.xp_ledger l
   where l.user_id = u.user_id and l.event not in ('redeem', 'shop')), 0);

create function private.xp_lifetime() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.event in ('redeem', 'shop') then return null; end if;
  insert into public.user_xp (user_id, lifetime_xp) values (new.user_id, new.points)
  on conflict (user_id) do update
    set lifetime_xp = greatest(public.user_xp.lifetime_xp + excluded.lifetime_xp, 0);
  return null;
end $$;

revoke all on function private.xp_lifetime() from public, anon, authenticated;

create trigger xp_lifetime after insert on public.xp_ledger
  for each row execute function private.xp_lifetime();
