-- 039: at 350 Coins a month the larger goods take over a year to save for; the TEST offers ended
-- 2027-02-09. Coins themselves never expire. Real partner offers need the same long validity.
update public.offers set valid_to = timestamptz '2028-12-31 23:59:59+00' where title like 'TEST – %';
