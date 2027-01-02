import 'dart:async' show unawaited;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/languages.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'blocker/blocker_provider.dart';
import 'l10n/app_l10n.dart';
import 'l10n/app_strings.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:window_manager/window_manager.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'config/app_config.dart';
import 'config/feature_flags.dart';
import 'data/database.dart';
import 'data/reminder.dart';
import 'data/db_connection.dart' show deleteDatabaseFile;
import 'data/seed_data.dart';
import 'data/providers/database_provider.dart';
import 'data/providers/dtn_provider.dart' show sortDtn;
import 'routing/app_router.dart';
import 'routing/routes.dart';
import 'settings/app_launch_prefs.dart';
import 'settings/kaal_settings.dart';
import 'settings/prefs_provider.dart';
import 'theme/kaal_theme.dart';
import 'util/platform_layout.dart';
import 'data/providers/auth_provider.dart';
import 'data/providers/ai_access_provider.dart';
import 'services/ad_breaks.dart';
import 'services/ad_service.dart';
import 'services/analytics_service.dart';
import 'services/apple_calendar_service.dart';
import 'services/apple_notes_service.dart';
import 'services/sync_service.dart';
import 'services/google_service.dart';
import 'services/notification_service.dart';
import 'services/dtn_controller.dart';
import 'services/crash_reporting.dart';
import 'l10n/now.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' show Intl;
import 'services/device_record.dart';
import 'services/login_log.dart';
import 'services/device_status.dart';
import 'data/providers/app_version_provider.dart';

/// iOS reports Reduce Motion separately from "disable animations"; this makes
/// every animation treat the two alike.
class _KaalBinding extends WidgetsFlutterBinding {
  @override
  bool get disableAnimations => super.disableAnimations || accessibilityFeatures.reduceMotion;
}

/// The phone's own font, including one the user chose on Android.
String get _phoneFont => switch (defaultTargetPlatform) {
      TargetPlatform.iOS => 'CupertinoSystemText',
      TargetPlatform.android => 'sans-serif',
      // Variable faces, so the weights the design asks for still apply.
      TargetPlatform.windows => 'Segoe UI Variable Text',
      TargetPlatform.macOS => '.AppleSystemUIFont',
      _ => 'Inter',
    };

void main() async {
  _KaalBinding();
  // First, so the error handlers installed below chain to Sentry's.
  await initCrashReporting();

  if (isDesktop) {
    // window_manager channel is not re-registered after hot restart on Windows
    // (only the Dart VM is restarted, not the native window). Safe to ignore.
    try {
      await windowManager.ensureInitialized();
      await windowManager.setMinimumSize(const Size(400, 700));
      await windowManager.setTitle('TaskEra - Focus & Task Planner');
    } catch (_) {
      // hot restart — window_manager channel not re-registered on Windows
    }
  }

  // edge-to-edge / overlay-style only apply on mobile — on Windows this call
  // extends content into the Win32 title bar, which sets viewPadding.top to the
  // full title-bar height and leaves the Scaffold body with ~40 px.
  if (!isDesktop) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ));
  }

  // Suppress MissingPluginException noise on hot restart:
  //  • app_links  — supabase_flutter EventChannel not re-registered after Dart restart
  //  • window_manager — same; can also escape the try-catch via a secondary future
  //    and reach dart_vm_initializer.cc as an "Unhandled Exception"
  final prevOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exception is MissingPluginException) {
      final msg = details.exception.toString();
      if (msg.contains('app_links') || msg.contains('window_manager')) return;
    }
    prevOnError?.call(details);
  };
  // Belt-and-suspenders: also suppress via PlatformDispatcher for async errors
  // that bypass FlutterError.onError entirely.
  final prevPlatformOnError = WidgetsBinding.instance.platformDispatcher.onError;
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    if (error is MissingPluginException &&
        error.toString().contains('window_manager')) {
      return true;
    }
    // Chain, don't replace: Sentry's async-error hook lives here.
    return prevPlatformOnError?.call(error, stack) ?? false;
  };

  // ── Supabase (auth + cloud DB + edge functions) ──────────────────────────
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
    ),
  );

  final prefs = await SharedPreferences.getInstance();
  await AppLaunchPrefs.recordInstallDate(prefs);
  await _replayFirstRunForTesters(prefs);

  // One-time cleanup: earlier builds seeded demo data. The app now ships empty
  // (kSeedDemoData=false), but an app UPDATE keeps the old database — so a device
  // upgrading from a seeded build would still show demo data. Wipe it ONCE here.
  // Detected via the old seeding flags; fresh installs never set these, so a
  // brand-new user's (empty) database is never touched.
  if (!kSeedDemoData && !(prefs.getBool('kaal.demoWiped') ?? false)) {
    final hadSeededData = (prefs.getBool('kaal.dataSeeded') ?? false) ||
        (prefs.getBool('kaal.listsSeeded') ?? false);
    if (hadSeededData) {
      await deleteDatabaseFile();
      await prefs.remove('kaal.dataSeeded');
      await prefs.remove('kaal.realData');
      await prefs.remove('kaal.listsSeeded');
    }
    await prefs.setBool('kaal.demoWiped', true);
  }

  final db = await _openDatabase();

  // Starter/demo content. Gated by kSeedDemoData so production builds start with
  // a completely empty app — every new user begins with a blank slate. Flip the
  // flag in lib/config/feature_flags.dart to pre-populate for dev/screenshots.
  if (kSeedDemoData) {
    // Seed default lists once on first launch
    if (!(prefs.getBool('kaal.listsSeeded') ?? false)) {
      if (await db.listsDao.isEmpty()) {
        await db.listsDao.seedDefaults();
      }
      await prefs.setBool('kaal.listsSeeded', true);
    }

    // Inject starter tasks, habits, goals, notes, calendar ONCE as permanent real
    // data. It is never auto-reseeded afterwards — switching language only changes
    // the UI, not your data.
    final currentLang   = prefs.getInt('kaal.lang') ?? 0;
    final alreadySeeded = prefs.getBool('kaal.dataSeeded') ?? false;
    final realDataReady = prefs.getBool('kaal.realData') ?? false;
    if (!alreadySeeded) {
      await seedDatabase(db, langIdx: currentLang);
      await prefs.setBool('kaal.dataSeeded', true);
      await prefs.setBool('kaal.realData', true);
    } else if (!realDataReady) {
      // One-time migration off the old auto-reseeding "demo data" model: refresh
      // once in the current language to clear stale/wrong-language rows, then keep
      // everything as permanent real data from here on.
      await reseedDatabase(db, langIdx: currentLang);
      await prefs.setBool('kaal.realData', true);
    }
  }

  // ── Product analytics ─────────────────────────────────────────────────────
  // Mint/load the anonymous id, then bind to the signed-in user if there is one.
  // The launch event + screen tracking start from KaalApp (after the opt-out is
  // applied). No-op until a PostHog key is set in AppConfig.
  await AnalyticsService.instance.init(prefs);
  final analyticsUid = Supabase.instance.client.auth.currentUser?.id;
  if (analyticsUid != null) AnalyticsService.instance.identify(analyticsUid);
  setCrashUser(analyticsUid);

  // ── Notifications ────────────────────────────────────────────────────────
  // Date names for every app language (notifications format outside widgets).
  await initializeDateFormatting();
  nowStrings = AppStrings(prefs.getInt('kaal.lang') ?? 0);
  await AppStrings.load(nowStrings.langIdx);
  Intl.defaultLocale = intlLocaleAt(nowStrings.langIdx);
  await NotificationService.instance.init();
  // A new user is asked after their first task instead (FirstTaskScreen).
  if (AppLaunchPrefs.onboardingDone(prefs)) {
    await NotificationService.instance.requestPermission();
  }
  // ── Ads (AdMob) ──────────────────────────────────────────────────────────
  // Free-plan only; no-ops on desktop/web. Non-blocking so startup isn't slowed.
  AdService.instance.configure(installedAt: AppLaunchPrefs.installDate(prefs));

  // Reschedule all notifications from current DB state on each launch.
  // This keeps alarms alive after device reboots.
  unawaited(_rescheduleNotifications(db, prefs));
  // Re-arm user-set reminders & alarms (stored in prefs) after reboot/relaunch.
  unawaited(_rescheduleReminders(prefs));

  final initialLocation = _computeInitialLocation(prefs);
  final router = buildAppRouter(initialLocation, prefs);

  runApp(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appDatabaseProvider.overrideWithValue(db),
    ],
    child: KaalApp(router: router),
  ));
}

// In debug builds: probe the DB before returning it. If the open or any basic
// query throws (e.g. due to a botched migration from a dev-iteration DB), wipe
// the file and return a fresh AppDatabase. Remove this wrapper before release.
Future<AppDatabase> _openDatabase() async {
  if (!kDebugMode) return AppDatabase();
  try {
    final db = AppDatabase();
    // Force the connection open and run one query — surfaces migration errors.
    await db.customSelect('PRAGMA user_version').get();
    return db;
  } catch (e) {
    debugPrint('[TaskEra] DB open failed ($e) — wiping dev database and recreating');
    await deleteDatabaseFile();
    return AppDatabase();
  }
}

Future<void> _rescheduleReminders(SharedPreferences prefs) async {
  try {
    final raw = prefs.getStringList('kaal.reminders') ?? const [];
    final reminders = <Reminder>[];
    for (final s in raw) {
      try {
        reminders.add(Reminder.decode(s));
      } catch (_) {/* skip malformed */}
    }
    await NotificationService.instance.rescheduleReminders(reminders);
  } catch (_) {/* non-fatal */}
}

Future<void> _rescheduleNotifications(AppDatabase db, SharedPreferences prefs) async {
  try {
    final tasks  = await db.tasksDao.watchAll().first;
    final habits = await db.habitsDao.watchAll().first;
    final goals  = await db.goalsDao.watchAll().first;
    final events = await db.calendarDao.watchAll().first;
    final toggles = {
      'notifTasks':    prefs.getBool('kaal.toggle.notifTasks')    ?? true,
      'notifHabits':   prefs.getBool('kaal.toggle.notifHabits')   ?? true,
      'notifGoals':    prefs.getBool('kaal.toggle.notifGoals')    ?? true,
      'notifCalendar': prefs.getBool('kaal.toggle.notifCalendar') ?? true,
      'notifInbox':    prefs.getBool('kaal.toggle.notifInbox')    ?? true,
      'notifFocus':    prefs.getBool('kaal.toggle.notifFocus')    ?? true,
      'notifQuickActions': prefs.getBool('kaal.toggle.notifQuickActions') ?? false,
    };
    // No Riverpod ref here (this runs before the widget tree exists) — derive
    // the current DTN task the same way dtnTaskProvider does, so its own due
    // reminder isn't double-scheduled alongside the DTN card.
    final useScore = prefs.getBool('kaal.toggle.scoreRec') ?? true;
    final dtnCandidates = tasks.where((t) => !t.isDone && t.quadrant <= 3).toList();
    final dtnSorted = sortDtn(dtnCandidates, useScore: useScore);
    final dtnTaskId = dtnSorted.isEmpty ? null : dtnSorted.first.id;
    await NotificationService.instance.rescheduleAll(
      tasks: tasks, habits: habits, goals: goals, events: events,
      notifToggles: toggles,
      dtnTaskId: dtnTaskId,
    );
  } catch (_) {
    // Non-fatal — notifications degrade gracefully if DB read fails at launch.
  }
}

/// iOS only: a TestFlight install has a sandbox receipt, an App Store one does not.
Future<void> _replayFirstRunForTesters(SharedPreferences prefs) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
  try {
    if (await const MethodChannel('taskera/env').invokeMethod<bool>('isTestFlight') != true) return;
    final info = await PackageInfo.fromPlatform();
    await AppLaunchPrefs.replayFirstRunOnNewBuild(prefs, '${info.version}+${info.buildNumber}');
  } catch (_) {
    // Never block startup over a tester convenience.
  }
}

String _computeInitialLocation(SharedPreferences prefs) {
  final onboarded = AppLaunchPrefs.onboardingDone(prefs);
  final authed    = AppLaunchPrefs.skipAuth(prefs) ||
      Supabase.instance.client.auth.currentUser != null;

  // Fresh install: pick a language before anything else (splash, sign-in).
  // Users who already finished onboarding on an older build never see it.
  if (!onboarded && !AppLaunchPrefs.languageChosen(prefs)) {
    return KaalRoutes.language;
  }

  // If the app was cold-started by tapping a notification, land directly on its
  // target screen (skip the splash) — but only once the user is past onboarding
  // and auth, so we never bypass those gates.
  final route = NotificationService.consumePendingRoute();
  if (route != null && onboarded && authed) return route;

  // Quote splash policy: show it on a genuine fresh start — first run / sign-in,
  // a new calendar day, or an idle gap of 8h+. Skip it (go straight to Focus,
  // feels like a resume) only when a returning signed-in user reopens the same
  // calendar day within 8 hours — i.e. Android killed us while backgrounded.
  if (onboarded && authed &&
      AppLaunchPrefs.wasActiveSameDayWithin(prefs, const Duration(hours: 8))) {
    return KaalRoutes.tasks;
  }

  // Otherwise start at the quote splash — it routes forward based on auth state.
  return KaalRoutes.quote;
}

// Ordered to match settings screen accent picker
const _kAccents = [
  (Color(0xFF0A84FF), Color(0xFF409CFF), Color(0x1F0A84FF)), // blue
  (Color(0xFF7FBA00), Color(0xFF9FCD44), Color(0x1F7FBA00)), // green
  (Color(0xFFFF6B00), Color(0xFFFF8C42), Color(0x1FFF6B00)), // orange
  (Color(0xFFBF5AF2), Color(0xFFCF7BFF), Color(0x1FBF5AF2)), // purple
  (Color(0xFFFF2D55), Color(0xFFFF6578), Color(0x1FFF2D55)), // red
  (Color(0xFF00BCD4), Color(0xFF4DD0E1), Color(0x1F00BCD4)), // cyan
  (Color(0xFF155EEF), Color(0xFF168BFF), Color(0x1F155EEF)), // cobalt (glass theme)
];

const _kFontFamilies  = ['Inter', 'Fraunces', 'Inter', 'Inter', 'Caveat Brush', 'Finger Paint'];
const _kFontSizeScales = [0.85, 1.0, 1.15, 1.3];
// Numbers font (stat counts, streaks, timer digits) — picked independently
// of the general UI font above.

class KaalApp extends ConsumerStatefulWidget {
  final GoRouter router;
  const KaalApp({super.key, required this.router});

  @override
  ConsumerState<KaalApp> createState() => _KaalAppState();
}

class _KaalAppState extends ConsumerState<KaalApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Product analytics — honor the opt-out, log the launch, then snapshot
    // settings (only actually sent if changed or stale — see AnalyticsService).
    AnalyticsService.instance.setEnabled(ref.read(kaalSettingsProvider).sw('analytics'));
    final analytics = AnalyticsService.instance;
    if (analytics.firstLaunch) analytics.capture('app_installed');
    widget.router.routerDelegate.addListener(_trackRoute);
    AnalyticsService.instance.captureSettingsSnapshot(
        settingsAnalyticsProps(ref.read(kaalSettingsProvider)),
        immediate: true);
    // Pull the server Pro entitlement (Razorpay webhook / store validators) when
    // a session was restored on launch.
    refreshProEntitlement(ref);
    _sync(); // a restored session fires no signedIn event
    unawaited(_appOpened());
    ref.read(appleNotesProvider); // starts listening
  }

  void _trackRoute() => AnalyticsService.instance.trackRoute(widget.router);

  /// When the app last came to the front; null while it is in the background.
  DateTime? _openedAt;

  Future<void> _appOpened() async {
    _openedAt = DateTime.now();
    final status = await _deviceStatus();
    final analytics = AnalyticsService.instance;
    final on = status.notificationsOn, widgets = status.widgets;
    unawaited(analytics.capture('app_open', props: {
      r'$set': {
        if (on != null) 'notifications_granted': on,
        if (widgets != null) ...{'widgets': widgets, 'widget_count': widgets.length},
      },
    }));
    if (!mounted) return;
    if (analytics.enabled) {
      final changes =
          await takeStatusChanges(ref.read(sharedPreferencesProvider), status);
      changes.forEach((event, props) => analytics.capture(event, props: props));
    }
    await _recordDevice(status);
  }

  Future<DeviceStatus> _deviceStatus() async => (
        notificationsOn: await NotificationService.instance.enabled(),
        widgets: await readWidgets(),
      );

  Future<void> _recordDevice([DeviceStatus? known]) async {
    final status = known ?? await _deviceStatus();
    final appVersion = await ref.read(appVersionProvider.future);
    final device = await readDeviceModel();
    if (!mounted) return;
    unawaited(logLogin(Supabase.instance.client,
        prefs: ref.read(sharedPreferencesProvider),
        appVersion: appVersion,
        device: device));
    await recordDevice(Supabase.instance.client,
        enabled: ref.read(kaalSettingsProvider).sw('analytics'),
        appVersion: appVersion,
        notificationsOn: status.notificationsOn,
        widgets: status.widgets,
        device: device);
  }

  void _sync() {
    final sync = ref.read(syncServiceProvider)..startRealtime();
    unawaited(sync.syncAll());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _sync();
      // A permission dialog also "resumes"; only a return from the background counts.
      if (_openedAt == null) unawaited(_appOpened());
      ref.read(appleCalendarProvider.notifier).refresh();
      ref.read(appleNotesProvider.notifier).refresh();
    } else if (state == AppLifecycleState.paused && _openedAt != null) {
      AnalyticsService.instance.capture('app_background',
          props: {'seconds': DateTime.now().difference(_openedAt!).inSeconds});
      _openedAt = null;
    }
  }

  @override
  void dispose() {
    widget.router.routerDelegate.removeListener(_trackRoute);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Re-resolve the "System" theme when the OS switches between light and dark.
  @override
  void didChangePlatformBrightness() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final router = widget.router;
    // Keep analytics in step with the Settings → Privacy opt-out toggle.
    ref.listen(kaalSettingsProvider.select((s) => s.sw('analytics')),
        (_, on) => AnalyticsService.instance.setEnabled(on));
    // Realtime Pro entitlement — unlock/lock the moment the store validator or
    // webhook changes the row (re-fetches into the local cache via the same
    // path used on launch, so the expiry-aware isPro check stays consistent).
    // Ads are the Free plan only: the plan (cached, so known at launch) starts or stops them.
    // ponytail: idempotent call from build; fine while setAdFree stays a cheap flag + one-time start.
    AdService.instance.setAdFree(ref.watch(isAdFreeProvider));
    ref.watch(adBreaksProvider); // interstitials at natural breaks only
    // Keeps Android's copy of the blocker rules current.
    if (defaultTargetPlatform == TargetPlatform.android) ref.watch(blockerProvider);
    // Scheduled notifications carry their text, so rebuild them in the new language.
    ref.listen(kaalSettingsProvider.select((s) => s.lang), (_, lang) {
      nowStrings = AppStrings(lang);
      Intl.defaultLocale = intlLocaleAt(lang);
      final prefs = ref.read(sharedPreferencesProvider);
      unawaited(_rescheduleNotifications(ref.read(appDatabaseProvider), prefs));
      unawaited(_rescheduleReminders(prefs));
    });
    // Settings → Cloud sync takes effect at once.
    ref.listen(kaalSettingsProvider.select((s) => s.sw('cloudSync')), (_, on) {
      on ? _sync() : unawaited(ref.read(syncServiceProvider).stopRealtime());
    });
    ref.listen(serverProProvider, (_, next) {
      next.whenData((_) => refreshProEntitlement(ref));
    });
    ref.listen<AsyncValue<AuthState>>(authStateProvider, (_, next) {
      next.whenData((state) {
        if (state.event == AuthChangeEvent.signedIn) {
          AnalyticsService.instance
              .identify(Supabase.instance.client.auth.currentUser?.id ?? '');
          AnalyticsService.instance.capture('signed_in');
          setCrashUser(Supabase.instance.client.auth.currentUser?.id);
          unawaited(_recordDevice());
          final sync = ref.read(syncServiceProvider);
          refreshProEntitlement(ref);
          // Safety net: when sign-in completes (e.g. the Google OAuth deep link
          // returns), make sure the user actually lands on Focus. Only redirect
          // from the auth screens — never yank the user out of onboarding or an
          // in-app flow (e.g. linking a calendar from Settings).
          final path = router.routerDelegate.currentConfiguration.uri.path;
          final fromAuthScreen = path == KaalRoutes.quote ||
              path == KaalRoutes.signin ||
              path == KaalRoutes.signup;
          // Wait for the cloud pull before navigating, so the user never lands
          // on a Focus screen that still looks empty while the pull is in flight.
          sync.syncAll().then((_) {
            sync.startRealtime();
            if (fromAuthScreen) router.go(KaalRoutes.focus);
          });
        }
        if (state.event == AuthChangeEvent.signedOut) {
          AnalyticsService.instance.capture('signed_out');
          AnalyticsService.instance.resetIdentity();
          setCrashUser(null);
          refreshProEntitlement(ref); // clears the server entitlement flag
          ref.read(syncServiceProvider).stopRealtime();
          // Drop the previous user's Google API tokens so the next account can't
          // reach their Gmail/Calendar.
          ref.read(googleServiceProvider).disconnect();
          router.go(KaalRoutes.signin);
        }
      });
    });

    // Note: seeded content is permanent real data — switching language only
    // re-localizes the UI, it does not wipe or re-seed your data.

    final s = ref.watch(kaalSettingsProvider);

    final systemDark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;

    final themeMode = switch (s.theme) {
      0 => KaalThemeMode.dark,
      1 => KaalThemeMode.light,
      2 => KaalThemeMode.glass,
      // 3 = System → follow the OS: glass for dark, light for light.
      _ => systemDark ? KaalThemeMode.glass : KaalThemeMode.light,
    };
    final ac  = _kAccents[s.accent.clamp(0, _kAccents.length - 1)];
    // Font 0 is "System".
    final fam = s.font == 0 ? _phoneFont : _kFontFamilies[s.font.clamp(0, _kFontFamilies.length - 1)];
    // The design's text runs 11-13px, small beside the phone's own. With the
    // System font it is lifted to sit closer to what the phone shows elsewhere.
    final scale = _kFontSizeScales[s.fontSize.clamp(0, _kFontSizeScales.length - 1)] *
        (s.font == 0 ? 1.15 : 1.0);

    // A wallpaper dimmed less than designed is brighter behind the text, so
    // cards and secondary text get the same boost the Brightness slider gives.
    final fade = themeMode == KaalThemeMode.glass
        ? (1 - s.dimGlass / KaalSettingsState.defaultDimGlass).clamp(0.0, 1.0)
        : 0.0;

    final themeData = KaalThemeData.fromMode(
      themeMode,
      accent: ac.$1, accent2: ac.$2, accentBg: ac.$3,
      fontFamily: fam,
      numberFontFamily: fam,
      fontSizeScale: scale,
      plainText: s.sw('plainText'),
      glassOpacity: s.glassOpacity,
      contrastText: s.sw('contrastText'),
      glassBlur: s.sw('glassBlur'),
      brightness: fade > s.appBrightness ? fade : s.appBrightness,
    );

    nowStrings = AppStrings(s.lang);
    Intl.defaultLocale = intlLocaleAt(s.lang);

    return KaalTheme(
      data: themeData,
      child: MaterialApp.router(
        title: trNow("TaskEra - Focus & Task Planner"),
        debugShowCheckedModeBanner: false,
        locale: localeAt(s.lang),
        supportedLocales: [for (var i = 0; i < kLanguages.length; i++) localeAt(i)],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        scrollBehavior: const _KaalScrollBehavior(),
        routerConfig: router,
        theme: ThemeData(
          useMaterial3: true,
          // Text that names no family still gets the chosen font.
          fontFamily: fam,
          colorScheme: const ColorScheme.dark(),
          scaffoldBackgroundColor: Colors.transparent,
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          // The floating bottom-nav pill (≈50px content height, rendered in a
          // separate Stack layer above the Scaffold) isn't known to the Scaffold,
          // so floating snackbars sit under it. Lift every snackbar above the nav
          // by adding the nav height to the default bottom inset (10 → 64).
          snackBarTheme: const SnackBarThemeData(
            behavior: SnackBarBehavior.floating,
            insetPadding: EdgeInsets.fromLTRB(15, 5, 15, 64),
          ),
        ),
        builder: (context, child) => AppL10n(
          strings: AppStrings(s.lang),
          // Dark status-bar icons on the light theme, or they vanish into it.
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: (themeMode == KaalThemeMode.light
                    ? SystemUiOverlayStyle.dark
                    : SystemUiOverlayStyle.light)
                .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
            ),
            child: Directionality(
            textDirection: isRtlLanguage(s.lang) ? TextDirection.rtl : TextDirection.ltr,
            child: MediaQuery(
              // The app's own size on top of the phone's. Capped because rows
              // of fixed height clip beyond this.
              data: MediaQuery.of(context).copyWith(
                // The Mac title bar is see-through: keep content below its buttons.
                padding: defaultTargetPlatform == TargetPlatform.macOS
                    ? MediaQuery.paddingOf(context).copyWith(top: 28)
                    : null,
                textScaler: TextScaler.linear(
                    (scale * MediaQuery.textScalerOf(context).scale(14) / 14).clamp(0.8, 1.6)),
                disableAnimations: MediaQuery.disableAnimationsOf(context) ||
                    View.of(context).platformDispatcher.accessibilityFeatures.reduceMotion,
              ),
              child: DtnController(router: router, child: child!),
            ),
          ),
          ),
        ),
      ),
    );
  }
}

// Removes overscroll glow and scrollbar indicators app-wide.
class _KaalScrollBehavior extends ScrollBehavior {
  const _KaalScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
      BuildContext context, Widget child, ScrollableDetails details) =>
      child;

  @override
  Widget buildScrollbar(
      BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}
