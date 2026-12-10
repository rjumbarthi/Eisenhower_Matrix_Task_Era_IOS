-- 021_audit_cascade_fix.sql — fixes 019's rp_ledger delete audit.
-- 019 assumed pg_trigger_depth() > 1 inside an FK cascade; it is 1, so
-- deleting an account copied that user's ledger rows into audit_log.
-- Now: log only when the owning account still exists (a manual delete).
-- During the account-deletion cascade the auth.users row is already gone.
-- Verified on production 2026-12-11 with a rolled-back test.
--
-- Rollback: re-run the 019 definition of private.rp_ledger_audit_delete().

create or replace function private.rp_ledger_audit_delete() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from auth.users where id = old.user_id) then
    insert into public.audit_log (actor, actor_role, tbl, op, row_key, old_row)
    values (auth.uid(), private.audit_actor_role(), 'rp_ledger', 'DELETE', old.id::text, to_jsonb(old));
  end if;
  return null;
end $$;

revoke all on function private.rp_ledger_audit_delete() from public, anon, authenticated;
