// All configuration constants — fill these in after running through SETUP.md.
// NEVER commit real API keys to git. Add this file to .gitignore or use
// `flutter run --dart-define=SUPABASE_URL=...` to inject at build time.
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

class AppConfig {
  AppConfig._();

  // ── Supabase ─────────────────────────────────────────────────────────────
  // Kaal's data lives in the `public` schema. TaskEra shares this Supabase
  // project but is isolated in its own `taskera` schema (auth.users is shared).
  static const supabaseUrl     = 'https://dutlcoxtxmnqektttffg.supabase.co';
  static const supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImR1dGxjb3h0eG1ucWVrdHR0ZmZnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODAyMTk2MzcsImV4cCI6MjA5NTc5NTYzN30.zWEkDSfSH8IS8IuhTx7f3bzoRkwo9FnILvOk2aGmxoM';

  // ── PostHog product analytics ─────────────────────────────────────────────
  // app.posthog.com → Project Settings → Project API Key (starts with `phc_`).
  // This is a write-only client key — safe to ship, like the Supabase anon key.
  // Host: https://us.i.posthog.com (US cloud) or https://eu.i.posthog.com (EU).
  // Until a real key is set, analytics is a silent no-op.
  static const posthogApiKey = 'phc_nEcKaahQ8LNtcWA7dorcT62aosSuSUHVq4wwj9kzeTTW';
  static const posthogHost   = 'https://us.i.posthog.com';

  // ── Payments ──────────────────────────────────────────────────────────────
  // Subscription product IDs. Intended to be the SAME id on both stores, but
  // the iOS App Store Connect subscriptions were created as
  // com.port443.kaal.pro.monthly/.annual instead of kaal_pro_monthly/annual —
  // and Apple product IDs can never be edited once created — so iOS gets its
  // own constants here while Android keeps the original plain ids. UPI/cards
  // appear inside Play's checkout in India automatically — no separate UPI
  // SDK is used for the in-app purchase.
  static const _proMonthlyProductIdAndroid = 'kaal_pro_monthly';
  static const _proAnnualProductIdAndroid  = 'kaal_pro_annual';
  static const proMonthlyProductIdIOS = 'com.port443.kaal.pro.monthly';
  static const proAnnualProductIdIOS  = 'com.port443.kaal.pro.annual';
  // Basic (no ads) — created in the SAME subscription group as Pro in each store.
  // validate-purchase maps only the four Pro ids to plan 'pro'; anything else is Basic.
  static const _basicMonthlyProductIdAndroid = 'kaal_basic_monthly';
  static const _basicAnnualProductIdAndroid  = 'kaal_basic_annual';
  static const basicMonthlyProductIdIOS = 'com.port443.kaal.basic.monthly';
  static const basicAnnualProductIdIOS  = 'com.port443.kaal.basic.annual';

  // iPhone and Mac share one App Store record (universal purchase), so both
  // use the App Store product ids.
  static bool get _apple => !kIsWeb && (Platform.isIOS || Platform.isMacOS);

  static String get proMonthlyProductId =>
      _apple ? proMonthlyProductIdIOS : _proMonthlyProductIdAndroid;
  static String get proAnnualProductId =>
      _apple ? proAnnualProductIdIOS : _proAnnualProductIdAndroid;
  static String get basicMonthlyProductId =>
      _apple ? basicMonthlyProductIdIOS : _basicMonthlyProductIdAndroid;
  static String get basicAnnualProductId =>
      _apple ? basicAnnualProductIdIOS : _basicAnnualProductIdAndroid;

  // Kaal and TaskEra share one Supabase project, so validate-purchase (which
  // verifies receipts against Apple/Google) can't tell which app's bundle ID
  // to check from a single global secret alone — sent explicitly per request
  // instead. Same reverse-DNS id on both stores.
  static const bundleId = 'com.port443.kaal';

  // Razorpay payment LINK (razorpay.me/... or a generated Payment Link). Opened
  // in an external browser for a UPI checkout on your website — kept OUTSIDE the
  // in-app purchase flow to stay within Play/Apple policy. Empty = not set up.
  static const razorpayUpiLink = 'https://razorpay.me/@Kaal_App';

  // ── Google OAuth ──────────────────────────────────────────────────────────
  // Kaal's Google Cloud project (657874499735), registered to com.port443.kaal.
  static const googleClientIdWeb     = '657874499735-qmbr8p3uhi0kppu4q0vg4a99cs7c19n9.apps.googleusercontent.com';
  static const googleClientIdIos     = '657874499735-v5ocrfin2as18hgu3lv3ba726vdggsmp.apps.googleusercontent.com';
  static const googleClientIdAndroid = '657874499735-3qf3r8malkpfduv72gmqjhncvfudhaq9.apps.googleusercontent.com';

  // ── Azure / Microsoft ─────────────────────────────────────────────────────
  // portal.azure.com → App Registrations → New Registration
  static const azureClientId       = 'YOUR_AZURE_APP_CLIENT_ID';
  static const azureTenantId       = 'common'; // or your specific tenant
  static const microsoftRedirectUri = 'kaalapp://microsoft-auth';

  // ── Deep-link scheme ──────────────────────────────────────────────────────
  // Must match the scheme registered in AndroidManifest.xml and Info.plist.
  // Also set as the redirect URL in Supabase Dashboard → Auth → URL Configuration.
  static const deepLinkScheme = 'io.supabase.kaalapp';

  // Notion — notion.so/my-integrations → New integration → OAuth 2.0
  static const notionClientId     = 'YOUR_NOTION_CLIENT_ID';
  static const notionClientSecret = 'YOUR_NOTION_CLIENT_SECRET';

  // Todoist — todoist.com/app_console → New app; redirect: kaalapp://todoist-auth
  static const todoistClientId     = 'YOUR_TODOIST_CLIENT_ID';
  static const todoistClientSecret = 'YOUR_TODOIST_CLIENT_SECRET';

  // Slack — api.slack.com/apps → Create app; redirect: kaalapp://slack-auth
  static const slackClientId     = 'YOUR_SLACK_CLIENT_ID';
  static const slackClientSecret = 'YOUR_SLACK_CLIENT_SECRET';

  // Jira — developer.atlassian.com → OAuth 2.0 (3LO); redirect: kaalapp://jira-auth
  static const jiraClientId = 'YOUR_ATLASSIAN_CLIENT_ID';

  // Asana — app.asana.com/-/developer_console → New app; redirect: kaalapp://asana-auth
  static const asanaClientId = 'YOUR_ASANA_CLIENT_ID';

  // Linear — linear.app/settings/api → New OAuth app; redirect: kaalapp://linear-auth
  static const linearClientId = 'YOUR_LINEAR_CLIENT_ID';

  // GitHub — github.com/settings/applications/new; redirect: kaalapp://github-auth
  static const githubClientId     = 'YOUR_GITHUB_CLIENT_ID';
  static const githubClientSecret = 'YOUR_GITHUB_CLIENT_SECRET';
}
