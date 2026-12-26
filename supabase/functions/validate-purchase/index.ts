// Supabase Edge Function — validate-purchase
//
// The app calls this after a Play/App Store purchase (with the buyer's Supabase
// JWT). We derive the user from the JWT (so the client can't spoof who to grant),
// verify the receipt/token with the store, then upsert public.pro_entitlements.
// The realtime subscription on that row unlocks Pro in the app.
//
// iOS: in_app_purchase_storekit uses StoreKit2 on modern iOS, so
// verificationData.serverVerificationData is a StoreKit2 transaction JWS, NOT
// a legacy base64 receipt — the old verifyReceipt endpoint always rejects it
// as malformed (status 21002). We call Apple's modern App Store Server API
// instead, authenticated with our own ES256-signed JWT (APPLE_IAP_* secrets,
// from the In-App Purchase key in App Store Connect → Users and Access →
// Integrations → Keys).
//
// IMPORTANT: until Kaal is actually released on the App Store, Apple's
// PRODUCTION App Store Server API returns 401 (not 404) for every request,
// regardless of environment — confirmed by other developers hitting the same
// issue pre-release. So the sandbox fallback must trigger on ANY non-OK
// response, not just 404, or it never actually reaches sandbox. Once Kaal is
// live on the App Store this still works correctly (production will then
// return real 404s for genuinely-sandbox-only transactions).
//
// Secrets: supabase secrets set APPLE_IAP_KEY_ID=... APPLE_IAP_ISSUER_ID=...
//          APPLE_IAP_PRIVATE_KEY='-----BEGIN PRIVATE KEY-----...' APPLE_BUNDLE_ID=...
//          GOOGLE_PLAY_SERVICE_ACCOUNT='{...}' (Play, JSON)
//
// FAIL CLOSED: if a store's secrets are missing we return 503 and write
// NOTHING — no unverified grant, and no wrongful revoke of a real subscriber.
//
// ONE PURCHASE, ONE ACCOUNT: each entitlement records the store transaction id
// (Apple originalTransactionId / Play purchase token). See resolveTxnOwnership.

import { isOAuthToken } from "../_shared/oauth.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

interface Entitlement {
  valid: boolean;
  status: "active" | "cancelled" | "grace_period" | "billing_retry" | "expired" | "revoked";
  currentPeriodEnd: string | null;
  willRenew: boolean;
  txnId?: string;        // store-side id that identifies this purchase
  productId?: string;    // product id the STORE verified (never the client's claim)
  configError?: boolean; // our secrets are missing — don't touch the DB
  debug?: string;        // logged server-side only, never stored or returned
}

const EXPIRED: Entitlement = { valid: false, status: "expired", currentPeriodEnd: null, willRenew: false };
const CONFIG_ERROR: Entitlement = { ...EXPIRED, configError: true };

// Plan from the store-verified product id (migration 030). Only the four Pro
// products grant Pro; any other valid subscription of this app is Basic.
const PRO_PRODUCTS = new Set([
  "kaal_pro_monthly", "kaal_pro_annual",
  "com.port443.kaal.pro.monthly", "com.port443.kaal.pro.annual",
]);
export function planFor(productId: string | undefined): "pro" | "basic" {
  return productId && PRO_PRODUCTS.has(productId) ? "pro" : "basic";
}

function b64url(s: string): string {
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
function b64urlBytes(bytes: Uint8Array): string {
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return b64url(s);
}

function decodeJwsPayload(jws: string): any {
  const parts = jws.split(".");
  if (parts.length < 2) throw new Error("not a JWS");
  const payload = parts[1].replace(/-/g, "+").replace(/_/g, "/");
  const padded = payload + "=".repeat((4 - (payload.length % 4)) % 4);
  return JSON.parse(atob(padded));
}

// Our own ES256-signed JWT to authenticate to Apple's App Store Server API.
// `bundleIdOverride` is the calling app's own id (TaskEra and Kaal share this
// function/project, so a single APPLE_BUNDLE_ID secret can't serve both —
// the client tells us which app it is; absent that we fall back to the env
// default for older clients that don't send it yet).
async function appStoreServerJwt(bundleIdOverride?: string): Promise<string> {
  const keyId = Deno.env.get("APPLE_IAP_KEY_ID")!;
  const issuerId = Deno.env.get("APPLE_IAP_ISSUER_ID")!;
  const bundleId = bundleIdOverride || Deno.env.get("APPLE_BUNDLE_ID") || "com.port443.kaal";
  const pem = Deno.env.get("APPLE_IAP_PRIVATE_KEY")!;

  const now = Math.floor(Date.now() / 1000);
  const header = { alg: "ES256", kid: keyId, typ: "JWT" };
  const payload = {
    iss: issuerId, iat: now, exp: now + 1200, aud: "appstoreconnect-v1", bid: bundleId,
    nonce: crypto.randomUUID(),
  };
  const unsigned = `${b64url(JSON.stringify(header))}.${b64url(JSON.stringify(payload))}`;

  const pkcs8 = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s/g, "");
  const der = Uint8Array.from(atob(pkcs8), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(unsigned),
  );
  return `${unsigned}.${b64urlBytes(new Uint8Array(sig))}`;
}

// iOS — App Store Server API. `transactionJws` is the StoreKit2 transaction
// JWS from the client. We decode it locally only to extract the transaction
// id; the entitlement decision comes from Apple's authoritative
// /inApps/v1/subscriptions lookup (real subscription status + auto-renew).
async function verifyApple(transactionJws: string, productId: string, bundleId?: string): Promise<Entitlement> {
  if (!Deno.env.get("APPLE_IAP_KEY_ID") || !Deno.env.get("APPLE_IAP_ISSUER_ID") || !Deno.env.get("APPLE_IAP_PRIVATE_KEY")) {
    console.error("[validate-purchase] APPLE_IAP_* secrets not set — refusing to validate");
    return CONFIG_ERROR;
  }
  try {
    const decoded = decodeJwsPayload(transactionJws);
    const originalTransactionId = decoded.originalTransactionId ?? decoded.transactionId;
    if (!originalTransactionId) return { ...EXPIRED, debug: "no_transaction_id_in_jws" };

    const lookup = async (base: string) => {
      const jwt = await appStoreServerJwt(bundleId); // fresh JWT (with new nonce) per call
      return fetch(`${base}/inApps/v1/subscriptions/${originalTransactionId}`, {
        headers: { Authorization: `Bearer ${jwt}`, Accept: "application/json" },
      });
    };

    let res = await lookup("https://api.storekit.itunes.apple.com");
    let usedSandbox = false;
    // Pre-release apps get 401 from production regardless of environment, and
    // even post-release a genuinely-wrong-environment lookup can 404 — so any
    // non-OK production response falls back to sandbox rather than only 404.
    if (!res.ok) {
      usedSandbox = true;
      res = await lookup("https://api.storekit-sandbox.itunes.apple.com");
    }
    if (!res.ok) {
      const text = await res.text();
      return { ...EXPIRED, debug: `appstore_api_${res.status}_sb_${usedSandbox}_${text.slice(0, 120)}` };
    }

    const body = await res.json();
    const groups: any[] = body.data ?? [];
    let latestTxn: any = null;
    let latestRenewal: any = null;
    for (const g of groups) {
      for (const t of g.lastTransactions ?? []) {
        const info = t.signedTransactionInfo ? decodeJwsPayload(t.signedTransactionInfo) : null;
        if (productId && info?.productId !== productId) continue;
        if (!latestTxn || (info?.expiresDate ?? 0) > (latestTxn.expiresDate ?? 0)) {
          latestTxn = { ...info, status: t.status };
          latestRenewal = t.signedRenewalInfo ? decodeJwsPayload(t.signedRenewalInfo) : null;
        }
      }
    }
    if (!latestTxn) return { ...EXPIRED, debug: `no_matching_txn_sb_${usedSandbox}` };

    const expiresMs = Number(latestTxn.expiresDate ?? 0);
    const willRenew = latestRenewal?.autoRenewStatus === 1;
    const currentPeriodEnd = expiresMs ? new Date(expiresMs).toISOString() : null;
    const txnId = String(latestTxn.originalTransactionId ?? originalTransactionId);
    const verified = latestTxn.productId ? String(latestTxn.productId) : undefined;

    // Apple subscription status: 1 active, 2 expired, 3 billing retry, 4 billing grace period, 5 revoked.
    switch (latestTxn.status) {
      case 1: return { valid: true, status: willRenew ? "active" : "cancelled", currentPeriodEnd, willRenew, txnId, productId: verified };
      case 3: return { valid: true, status: "billing_retry", currentPeriodEnd, willRenew, txnId, productId: verified };
      case 4: return { valid: true, status: "grace_period", currentPeriodEnd, willRenew, txnId, productId: verified };
      case 5: return { valid: false, status: "revoked", currentPeriodEnd, willRenew: false, txnId, productId: verified };
      case 2:
      default: return { valid: false, status: "expired", currentPeriodEnd, willRenew, txnId, productId: verified };
    }
  } catch (e) {
    console.error("[validate-purchase] Apple verify threw", e);
    return { ...EXPIRED, debug: `exception_${e instanceof Error ? e.message : String(e)}`.slice(0, 200) };
  }
}

// Exchange the service-account key for a short-lived androidpublisher token.
async function googleAccessToken(sa: { client_email: string; private_key: string }): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const claim = {
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/androidpublisher",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  };
  const unsigned = `${b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }))}.${b64url(JSON.stringify(claim))}`;
  const pem = sa.private_key
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned));
  const jwt = `${unsigned}.${b64urlBytes(new Uint8Array(sig))}`;
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=${jwt}`,
  });
  const json = await res.json();
  return json.access_token as string;
}

// Android — verify the subscription token via the Play Developer API.
async function verifyAndroid(productId: string, token: string, packageOverride?: string): Promise<Entitlement> {
  const saRaw = Deno.env.get("GOOGLE_PLAY_SERVICE_ACCOUNT");
  if (!saRaw) {
    console.error("[validate-purchase] GOOGLE_PLAY_SERVICE_ACCOUNT not set — refusing to validate");
    return CONFIG_ERROR;
  }
  try {
    const sa = JSON.parse(saRaw);
    const pkg = packageOverride || Deno.env.get("ANDROID_PACKAGE") || "com.port443.kaal";
    const accessToken = await googleAccessToken(sa);
    const url =
      `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${pkg}` +
      `/purchases/subscriptions/${productId}/tokens/${token}`;
    const res = await fetch(url, { headers: { Authorization: `Bearer ${accessToken}` } });
    if (!res.ok) return EXPIRED;
    const sub = await res.json();
    const expiresMs = Number(sub.expiryTimeMillis ?? 0);
    const expired = expiresMs > 0 && expiresMs <= Date.now();
    const currentPeriodEnd = expiresMs ? new Date(expiresMs).toISOString() : null;
    const willRenew = sub.autoRenewing === true;
    // A renewal keeps its token; an upgrade/re-subscribe links back to the old one.
    const txnId = String(sub.linkedPurchaseToken ?? token);
    // Google checked the token against this product id (it is in the URL).
    if (sub.paymentState === 0) {
      return { valid: false, status: "billing_retry", currentPeriodEnd, willRenew, txnId, productId };
    }
    if (expired) return { valid: false, status: "expired", currentPeriodEnd, willRenew, txnId, productId };
    return { valid: true, status: willRenew ? "active" : "cancelled", currentPeriodEnd, willRenew, txnId, productId };
  } catch (e) {
    console.error("[validate-purchase] Android verify failed", e);
    return EXPIRED;
  }
}

// One store purchase may unlock Pro on ONE account at a time.
// Policy: TRANSFER — the newest account to validate the purchase gets Pro and
// any other account holding it loses Pro (realtime pushes the revoke).
// This matches store "Restore purchases" expectations (reinstall / new
// account keeps working) while stopping concurrent sharing.
// Returns true if the caller must be refused (unused under TRANSFER; the
// BLOCK alternative would return true when another account holds it).
async function resolveTxnOwnership(txnId: string, userId: string): Promise<boolean> {
  const { error } = await admin
    .from("pro_entitlements")
    .update({ is_pro: false, status: "revoked", source: "transferred", updated_at: new Date().toISOString() })
    .eq("store_txn_id", txnId)
    .neq("user_id", userId);
  if (error) throw error;
  return false;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (isOAuthToken(req.headers.get("Authorization"))) {
    return new Response("not allowed for connected apps", { status: 403 });
  }
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });

  try {
    const authHeader = req.headers.get("Authorization") ?? "";
    const jwt = authHeader.replace("Bearer ", "");
    const { data: userData } = await admin.auth.getUser(jwt);
    const userId = userData?.user?.id;
    if (!userId) return new Response("Unauthorized", { status: 401, headers: cors });

    let payload: { platform?: string; productId?: string; token?: string; bundleId?: string };
    try {
      payload = await req.json();
    } catch {
      return new Response("Bad JSON", { status: 400, headers: cors });
    }
    const { platform, productId, token, bundleId } = payload;
    if (!platform || !token) return new Response("Missing fields", { status: 400, headers: cors });

    const entitlement = platform === "ios"
      ? await verifyApple(token, productId ?? "", bundleId)
      : await verifyAndroid(productId ?? "", token, bundleId);

    if (entitlement.configError) {
      return new Response(JSON.stringify({ is_pro: false, error: "store validation not configured" }), {
        status: 503,
        headers: { ...cors, "Content-Type": "application/json" },
      });
    }
    if (entitlement.debug) console.warn("[validate-purchase]", userId, entitlement.debug);

    // Every shipping build is com.port443.kaal, whose entitlements live in `public`.
    const db = admin;

    if (entitlement.valid && entitlement.txnId) {
      const blocked = await resolveTxnOwnership(entitlement.txnId, userId);
      if (blocked) {
        return new Response(JSON.stringify({ is_pro: false, error: "purchase belongs to another account" }), {
          status: 409,
          headers: { ...cors, "Content-Type": "application/json" },
        });
      }
    }

    // A Basic purchase (or a lapsed Basic one) must never overwrite Pro the user is
    // still paying for — Android lets someone hold both as separate subscriptions.
    if (planFor(entitlement.productId) !== "pro") {
      const { data: cur } = await db.from("pro_entitlements")
        .select("is_pro, plan, status, current_period_end, store_txn_id").eq("user_id", userId).maybeSingle();
      const paidPro = cur?.is_pro === true && cur.plan === "pro" &&
        (!cur.current_period_end || Date.parse(cur.current_period_end) > Date.now());
      if (paidPro && cur.store_txn_id !== (entitlement.txnId ?? null)) {
        return new Response(JSON.stringify({
          is_pro: true, plan: "pro", status: cur.status, current_period_end: cur.current_period_end,
        }), { headers: { ...cors, "Content-Type": "application/json" } });
      }
    }

    const { error } = await db.from("pro_entitlements").upsert(
      {
        user_id: userId,
        is_pro: entitlement.valid,
        plan: planFor(entitlement.productId),
        status: entitlement.status,
        current_period_end: entitlement.currentPeriodEnd,
        will_renew: entitlement.willRenew,
        provider: platform === "ios" ? "appstore" : "play",
        source: "store",
        store_txn_id: entitlement.txnId ?? null,
        updated_at: new Date().toISOString(),
      },
      { onConflict: "user_id" },
    );
    if (error) {
      console.error("[validate-purchase] DB upsert failed", error);
      return new Response("DB error", { status: 500, headers: cors });
    }

    return new Response(JSON.stringify({
      is_pro: entitlement.valid,
      plan: planFor(entitlement.productId),
      status: entitlement.status,
      current_period_end: entitlement.currentPeriodEnd,
    }), {
      headers: { ...cors, "Content-Type": "application/json" },
    });
  } catch (e) {
    console.error("[validate-purchase] Unhandled error", e);
    return new Response(JSON.stringify({
      is_pro: false,
      error: e instanceof Error ? e.message : String(e),
    }), {
      status: 500,
      headers: { ...cors, "Content-Type": "application/json" },
    });
  }
});
