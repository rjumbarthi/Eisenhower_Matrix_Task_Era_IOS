// Server-side mirror of the app's ProEntitlement.isActive
// (lib/data/providers/ai_access_provider.dart). Keep the two in step.

const GRANTING = new Set(["active", "cancelled", "grace_period", "billing_retry"]);

export interface ProRow {
  is_pro?: boolean | null;
  plan?: string | null; // 'basic' | 'pro' (migration 030); Basic never grants Pro
  status?: string | null;
  current_period_end?: string | null;
}

export function grantsPro(row: ProRow | null | undefined, now = Date.now()): boolean {
  if (!row || row.is_pro !== true) return false;
  if ((row.plan ?? "pro") !== "pro") return false;
  if (!GRANTING.has(row.status ?? "")) return false;
  if (!row.current_period_end) return true; // no known expiry (manual/lifetime grant)
  return Date.parse(row.current_period_end) > now;
}
