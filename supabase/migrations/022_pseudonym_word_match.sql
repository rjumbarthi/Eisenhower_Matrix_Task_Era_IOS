-- 022_pseudonym_word_match.sql — fewer false positives in the pseudonym filter.
-- 020 matched every blocked word as a substring, so "Grapefruit" (rape),
-- "Dickens" (dick), "Badminton" (admin) and "Staffordshire" (staff) were
-- refused. Now each word has a match mode:
--   substring — unambiguous terms that hide inside other text (slurs, brand);
--   word      — must be a whole token, or the token plus a plural "s".
-- Tokens: the name split on non-alphanumerics, lower→Upper case changes and
-- letter↔digit changes ("RealAdmin2" → real, admin, 2).
-- ponytail: "theadmin" (no separator, no case change) passes word mode; the
-- Report action covers what the filter misses.
--
-- Rollback: alter table private.blocked_words drop column match;
--           re-run the 020 definition of public.set_pseudonym(text).

alter table private.blocked_words
  add column match text not null default 'substring' check (match in ('substring', 'word'));

update private.blocked_words set match = 'word' where word in
  ('kaal', 'admin', 'support', 'official', 'moderator', 'staff',
   'shit', 'bitch', 'fag', 'slut', 'rape', 'nazi', 'porn', 'dick', 'pussy', 'bastard');

create or replace function public.set_pseudonym(p_name text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  uid    uuid := auth.uid();
  name   text := btrim(coalesce(p_name, ''));
  flat   text := lower(regexp_replace(name, '[^A-Za-z0-9]', '', 'g'));
  tokens text[] := regexp_split_to_array(lower(
                     regexp_replace(regexp_replace(regexp_replace(name,
                       '([a-z])([A-Z])', '\1 \2', 'g'),
                       '([A-Za-z])([0-9])', '\1 \2', 'g'),
                       '([0-9])([A-Za-z])', '\1 \2', 'g')), '[^a-z0-9]+');
begin
  if uid is null then raise exception 'not_signed_in'; end if;
  if length(name) not between 3 and 20 or name !~ '^[A-Za-z0-9][A-Za-z0-9 _-]*$' then
    raise exception 'pseudonym_invalid';
  end if;
  if exists (select 1 from private.blocked_words w
              where (w.match = 'substring' and flat like '%' || w.word || '%')
                 or (w.match = 'word' and (w.word = any (tokens) or w.word || 's' = any (tokens)))) then
    raise exception 'pseudonym_not_allowed';
  end if;
  begin
    insert into public.community_profiles (user_id, pseudonym) values (uid, name)
      on conflict (user_id) do update set pseudonym = excluded.pseudonym, updated_at = now();
  exception when unique_violation then
    raise exception 'pseudonym_taken';
  end;
  return name;
end $$;

revoke all on function public.set_pseudonym(text) from public, anon;
grant execute on function public.set_pseudonym(text) to authenticated;
