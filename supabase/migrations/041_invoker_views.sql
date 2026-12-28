-- Supabase advisor "Security Definer View" on two views.
--
-- * user_skill_xp: 033 re-created it without security_invoker, so any signed-in
--   user could read everyone's skill XP. Put it back.
-- * community_feed: has to read tables that clients have no access to, so the
--   definer part moves into a function and the view over it is invoker. Same
--   columns and rows; the app is unchanged.
-- ponytail: the function returns every visible post before the app's limit
-- applies; give it a limit/cursor argument when the feed gets large.
-- Rollback: re-run the community_feed view from 020 with create or replace, then
--   drop function public.community_feed_rows();

alter view public.user_skill_xp set (security_invoker = true);

create function public.community_feed_rows()
returns table (id uuid, kind text, pseudonym text, created_at timestamptz, is_mine boolean,
               challenge text, units int, period_start text, rp_earned int, offer_type text,
               offer_title text, merchant_name text, disclosure text, offer_category text,
               rp_cost int, claim_status text)
language sql stable security definer set search_path = '' as $$
select p.id,
       p.kind,
       cp.pseudonym,
       p.created_at,
       p.user_id = auth.uid()            as is_mine,
       l.details ->> 'challenge'         as challenge,
       (l.details ->> 'units')::int      as units,
       l.details ->> 'period_start'      as period_start,
       (l.details ->> 'tier')::int       as rp_earned,   -- tier total, not the top-up delta
       o.offer_type,
       o.title                           as offer_title,
       m.name                            as merchant_name,
       o.disclosure,
       o.category                        as offer_category,
       r.rp_cost,
       r.status                          as claim_status
  from public.community_posts p
  join public.community_profiles cp on cp.user_id = p.user_id
  left join public.rp_ledger   l on l.id = p.ledger_id
  left join public.redemptions r on r.id = p.redemption_id
  left join public.offers      o on o.id = r.offer_id
  left join public.merchants   m on m.id = o.merchant_id
 where p.hidden_at is null
   and auth.uid() is not null
   and coalesce((select f.enabled from public.app_flags f where f.key = 'community'), false)
   and not exists (select 1 from public.community_blocks b
                    where b.blocker = auth.uid() and b.blocked = p.user_id);
$$;

revoke all on function public.community_feed_rows() from public, anon, authenticated;
grant execute on function public.community_feed_rows() to authenticated;

create or replace view public.community_feed with (security_invoker = true) as
select * from public.community_feed_rows();
