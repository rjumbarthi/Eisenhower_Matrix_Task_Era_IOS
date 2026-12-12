-- 034: TEST goods priced at 100 Coins per US$1 (US$50 = 5,000 Coins), plus test running shoes.
-- Still clearly labelled TEST: not real products, no real merchant. Prices are indicative US$ values.
update public.offers set rp_cost = case title
  when 'TEST – Running socks'   then 1000    -- ~US$10
  when 'TEST – Water bottle'    then 1500    -- ~US$15
  when 'TEST – Paperback book'  then 1200    -- ~US$12
  when 'TEST – Yoga mat'        then 3000    -- ~US$30
  when 'TEST – Smart watch'     then 20000   -- ~US$200
  else rp_cost end
where title like 'TEST – %';

with src as (select * from public.offers where title = 'TEST – Yoga mat' limit 1),
ins as (
  insert into public.offers (merchant_id, title, description, discount_label, rp_cost, valid_from, valid_to,
                             active, offer_type, category, fulfilment, funding_source, terms, instructions, disclosure)
  select merchant_id, 'TEST – Running shoes', 'Test item – not a real product.', discount_label, 8000, valid_from, valid_to,
         active, offer_type, 'walking_running', fulfilment, funding_source, terms, instructions, disclosure
    from src
  returning id)
insert into public.voucher_codes (offer_id, code)
select ins.id, 'TEST-SHOES-' || lpad(g::text, 4, '0') from ins, generate_series(1, 50) g;
