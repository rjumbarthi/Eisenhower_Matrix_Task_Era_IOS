import 'package:shared_preferences/shared_preferences.dart';

abstract final class AppLaunchPrefs {
  static const _onboardingDone = 'kaal.onboardingDone';
  static const _skipAuth       = 'kaal.skipAuth';
  static const _installDate    = 'kaal.installDate';
  static const _lastActive     = 'kaal.lastActiveAt';
  static const _eodShownDate   = 'kaal.eodShownDate'; // yyyymmdd
  static const _eodHour        = 'kaal.eodHour';      // 0–23, default 18 (6 PM)

  // ── Onboarding profile (written once on finish, read-only after) ─────────────
  static const _kRole  = 'kaal.profile.role';
  static const _kFocus = 'kaal.profile.focus';
  static const _kPeak  = 'kaal.profile.peak';

  static Future<void> saveProfile(
    SharedPreferences p, {
    int? role,
    int? focus,
    int? peak,
  }) async {
    if (role  != null) await p.setInt(_kRole,  role);
    if (focus != null) await p.setInt(_kFocus, focus);
    if (peak  != null) await p.setInt(_kPeak,  peak);
  }

  static int? profileRole(SharedPreferences p)  => p.getInt(_kRole);
  static int? profileFocus(SharedPreferences p) => p.getInt(_kFocus);
  static int? profilePeak(SharedPreferences p)  => p.getInt(_kPeak);

  // First-launch language picker — shown once, before the splash/sign-in.
  static const _langChosen = 'kaal.langChosen';
  static bool languageChosen(SharedPreferences p) => p.getBool(_langChosen) ?? false;
  static Future<void> markLanguageChosen(SharedPreferences p) =>
      p.setBool(_langChosen, true);

  // First-install feature slides — shown once, before onboarding.
  static const _introSeen = 'kaal.introSeen';
  static bool introSeen(SharedPreferences p) => p.getBool(_introSeen) ?? false;
  static Future<void> markIntroSeen(SharedPreferences p) => p.setBool(_introSeen, true);

  // TestFlight testers see the slides and onboarding again after every new build.
  static const _testerBuild = 'kaal.testerBuild';
  static Future<void> replayFirstRunOnNewBuild(SharedPreferences p, String build) async {
    if (p.getString(_testerBuild) == build) return;
    await p.remove(_introSeen);
    await p.remove(_onboardingDone);
    await p.remove('kaal.tourSeen'); // replay guided tour alongside first-run slides
    await p.setString(_testerBuild, build);
  }

  /// Next stop for a first-run user who hasn't finished onboarding.
  static String firstRunRoute(SharedPreferences p) => introSeen(p) ? '/onboard' : '/intro';

  static bool onboardingDone(SharedPreferences p) => p.getBool(_onboardingDone) ?? false;
  static bool skipAuth(SharedPreferences p)       => p.getBool(_skipAuth)       ?? false;

  static Future<void> completeOnboarding(SharedPreferences p) =>
      p.setBool(_onboardingDone, true);

  static Future<void> markSkipAuth(SharedPreferences p) =>
      p.setBool(_skipAuth, true);

  // Once a user has (or is creating) an account they're no longer local-only,
  // so the mandatory-paywall gate must stop applying.
  static Future<void> clearSkipAuth(SharedPreferences p) =>
      p.setBool(_skipAuth, false);

  // Records the first-launch date once; never overwrites.
  static Future<void> recordInstallDate(SharedPreferences p) async {
    if (p.getInt(_installDate) == null) {
      await p.setInt(_installDate, DateTime.now().millisecondsSinceEpoch);
    }
  }

  static DateTime? installDate(SharedPreferences p) {
    final ms = p.getInt(_installDate);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  // ── Last-active tracking — used to suppress the splash on quick re-launch ─────
  // Written when the app is backgrounded; read on cold start to tell a genuine
  // fresh start (show splash) from Android killing us while backgrounded and the
  // user reopening (skip splash — feels like a resume).
  static Future<void> recordActive(SharedPreferences p) =>
      p.setInt(_lastActive, DateTime.now().millisecondsSinceEpoch);

  // ── End-of-day reflection (splash-style) — show once per calendar day ────────
  static int _dayStamp(DateTime n) => n.year * 10000 + n.month * 100 + n.day;

  static bool eodShownToday(SharedPreferences p) =>
      p.getInt(_eodShownDate) == _dayStamp(DateTime.now());

  static Future<void> markEodShownToday(SharedPreferences p) =>
      p.setInt(_eodShownDate, _dayStamp(DateTime.now()));

  /// The hour (0–23, local) at/after which the end-of-day reflection may appear
  /// on app exit. Defaults to 18 (6 PM).
  static int eodHour(SharedPreferences p) => p.getInt(_eodHour) ?? 18;
  static Future<void> setEodHour(SharedPreferences p, int h) =>
      p.setInt(_eodHour, h.clamp(0, 23));

  /// Whether the end-of-day reflection should be shown now (on exit): it's the
  /// user's chosen EOD hour or later, and it hasn't been shown yet today.
  static bool shouldShowEodOnExit(SharedPreferences p) =>
      DateTime.now().hour >= eodHour(p) && !eodShownToday(p);

  static bool wasActiveWithin(SharedPreferences p, Duration within) {
    final ms = p.getInt(_lastActive);
    if (ms == null) return false;
    final last = DateTime.fromMillisecondsSinceEpoch(ms);
    return DateTime.now().difference(last) < within;
  }

  /// True when this cold start is a quick same-day reopen — last active was less
  /// than [within] ago AND on the same calendar day as now. Used to skip the
  /// splash: a new calendar day or an idle gap ≥ [within] both show it again.
  static bool wasActiveSameDayWithin(SharedPreferences p, Duration within) {
    final ms = p.getInt(_lastActive);
    if (ms == null) return false;
    final last = DateTime.fromMillisecondsSinceEpoch(ms);
    final now  = DateTime.now();
    if (now.difference(last) >= within) return false; // idle too long → splash
    return last.year == now.year &&
        last.month == now.month &&
        last.day == now.day; // different calendar day → splash
  }
}
