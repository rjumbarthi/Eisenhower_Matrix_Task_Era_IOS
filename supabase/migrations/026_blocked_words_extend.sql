-- 026: extend the pseudonym filter before community goes on (threat model T28).
-- English only; other app languages need a native-speaker list (owner).
-- 'word' = whole token (or +s), for terms that hide inside normal names
-- (cock/Hancock, anal/Analyst, cum/Cucumber); 'substring' = unambiguous.
-- Rollback: delete from private.blocked_words where word in (…list below…);

insert into private.blocked_words (word, match)
select w, m from (values
  -- slurs and hate
  ('faggot','substring'), ('retard','substring'), ('kike','word'), ('chink','word'),
  ('spic','word'), ('tranny','substring'), ('hitler','substring'), ('kkk','word'),
  ('heil','word'), ('jihad','word'),
  -- profanity and sexual
  ('motherf','substring'), ('twat','substring'), ('wank','substring'), ('dildo','substring'),
  ('cock','word'), ('cum','word'), ('anal','word'), ('penis','word'), ('vagina','word'),
  ('boob','word'), ('tits','word'), ('sex','word'), ('nude','word'), ('xxx','word'),
  ('horny','word'), ('piss','word'), ('crap','word'),
  -- impersonation
  ('helpdesk','word'), ('verified','word'), ('sysadmin','word'), ('mod','word')
) v(w, m)
where not exists (select 1 from private.blocked_words b where b.word = v.w);
