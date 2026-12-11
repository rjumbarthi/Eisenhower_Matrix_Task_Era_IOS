-- TestFlight test goods (owner request, 2026-12-11). Visible to every
-- signed-in user while app_flags.rewards is on — every title says TEST and
-- the codes do nothing. Prices are XP (migration 023).
--
-- REMOVE BEFORE LAUNCH (XP already spent on them is not refunded):
--   delete from public.redemptions where offer_id in (select o.id from public.offers o join public.merchants m on m.id = o.merchant_id where m.name = 'TaskEra Test Shop (not a real store)');
--   delete from public.voucher_codes where offer_id in (select o.id from public.offers o join public.merchants m on m.id = o.merchant_id where m.name = 'TaskEra Test Shop (not a real store)');
--   delete from public.offers where merchant_id in (select id from public.merchants where name = 'TaskEra Test Shop (not a real store)');
--   delete from public.merchants where name = 'TaskEra Test Shop (not a real store)';

with m as (
  insert into public.merchants (name) values ('TaskEra Test Shop (not a real store)') returning id
), o as (
  insert into public.offers (merchant_id, title, description, discount_label, rp_cost, valid_to,
                             category, terms, instructions)
  select m.id, g.title,
         'For TestFlight testing only. Nothing ships and the code does nothing.',
         'Test item – not real', g.xp, now() + interval '60 days', g.cat,
         'Test item. No real product or value.',
         'Nothing to do: this code only tests the claim flow.'
    from m, (values
      ('TEST – Running socks',  50,   'walking_running'),
      ('TEST – Water bottle',   100,  'fitness_essentials'),
      ('TEST – Paperback book', 150,  'learning'),
      ('TEST – Yoga mat',       250,  'fitness_equipment'),
      ('TEST – Smart watch',    5000, 'fitness_tech')) as g(title, xp, cat)
  returning id
)
insert into public.voucher_codes (offer_id, code)
select o.id, 'TEST-' || upper(substr(md5(o.id::text || n), 1, 8))
  from o, generate_series(1, 50) n;
