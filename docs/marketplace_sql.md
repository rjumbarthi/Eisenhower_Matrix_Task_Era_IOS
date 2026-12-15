# Marketplace SQL — run in Supabase SQL editor

No build needed. Changes go live the next time the app refreshes offers.

---

## Update coin cost of an existing offer

```sql
UPDATE offers
SET rp_cost = 500          -- new coin price
WHERE title ILIKE '%Apple Watch%';  -- or use the UUID: WHERE id = 'uuid-here'
```

Bulk price change (e.g. all watches):
```sql
UPDATE offers
SET rp_cost = 750
WHERE category = 'electronics' AND is_active = true;
```

---

## Browse all current offers (with merchant names)

```sql
SELECT
  o.id,
  o.title,
  m.name  AS merchant,
  o.rp_cost,
  o.category,
  o.offer_type,
  o.is_affiliate,
  o.valid_to,
  o.is_active
FROM offers o
LEFT JOIN merchants m ON m.id = o.merchant_id
ORDER BY o.rp_cost;
```

---

## Add a new merchant (if not already in the table)

```sql
INSERT INTO merchants (name)
VALUES ('Nike')
RETURNING id;   -- copy this id for the offer below
```

---

## Add a new good / offer

```sql
INSERT INTO offers (
  title,
  description,
  discount_label,
  rp_cost,
  valid_to,
  is_affiliate,
  offer_type,
  category,
  funding_source,
  merchant_id,
  image_url,     -- set to NULL for bundled brand-slide art, or a real photo URL
  retail_price,
  currency,
  instructions,
  terms,
  regions,       -- empty array = all regions
  is_active
) VALUES (
  'Nike Running Shoes',
  'Real running shoes from Nike — TaskEra sends one pair.',
  '100% off',
  1000,
  '2027-12-31',
  false,
  'discount',
  'fitness',
  'taskera',
  (SELECT id FROM merchants WHERE name = 'Nike'),
  NULL,          -- NULL = app shows brand slides carousel; set a URL for a real photo
  12000,         -- retail price in cents (or your currency's smallest unit)
  'USD',
  'We will reach out via your profile email within 14 days to confirm your size.',
  'One pair per user. While stocks last.',
  '{}',          -- {} = worldwide; or e.g. '{"IN","US"}'
  true
);
```

---

## Deactivate / pull an offer

```sql
UPDATE offers SET is_active = false WHERE id = 'uuid-here';
```

---

## Tips

- `image_url = NULL` → app shows the brand-slide carousel (Apple Watch / Samsung / Garmin, etc.)
- `image_url = 'https://…'` → app shows your real product photo
- Changes are live immediately on next app refresh (no build, no deploy)
- `regions` is a `text[]` column; use ISO 3166-1 alpha-2 codes (`IN`, `US`, `GB`, …)
