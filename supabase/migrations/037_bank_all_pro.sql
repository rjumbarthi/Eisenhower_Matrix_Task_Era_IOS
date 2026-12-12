-- 037: every Pro member is entitled to 350 Coins a month; whatever they do not earn from tasks and
-- habits goes to the community bank, including members who earned nothing (035 skipped those).
-- "Pro in month d": plan pro, not refunded/revoked, subscribed before the month ended and the
-- period not over before it began. created_at is new; existing rows start 2026-12-12.
-- ponytail: one entitlement row per user, so a lapse-and-return before the roll counts the gap
-- month; add an entitlement history table if that ever matters.
-- Rollback: re-create private.bank_roll from 035.
alter table public.pro_entitlements add column created_at timestamptz not null default now();

create or replace function private.bank_roll() returns void
language plpgsql security definer set search_path = '' as $$
declare d date; cur date := date_trunc('month', now() at time zone 'utc')::date;
begin
  perform pg_advisory_xact_lock(hashtext('coin_bank'));
  select (date_trunc('month', max(day)) + interval '1 month')::date into d from public.coin_bank_days;
  while d < cur loop
    insert into public.coin_bank_days (day, unused, contributors)
    select d, coalesce(sum(greatest(private.coin_month_cap() - coalesce(x.e, 0), 0)), 0)::int, count(*)::int
      from public.pro_entitlements p
      left join (select user_id, sum(points)::int e from public.xp_ledger
                  where event in ('task_done', 'habit_checkin', 'focus', 'goal_complete')
                    and awarded_at >= d and awarded_at < d + interval '1 month'
                  group by user_id) x on x.user_id = p.user_id
     where p.plan = 'pro' and p.status not in ('refunded', 'revoked')
       and p.created_at < d + interval '1 month'
       and (p.current_period_end is null or p.current_period_end >= d);
    d := (d + interval '1 month')::date;
  end loop;
end $$;
