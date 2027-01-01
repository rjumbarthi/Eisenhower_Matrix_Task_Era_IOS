import '../l10n/app_strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/analytics_service.dart';
import '../widgets/wallpaper_background.dart';
import 'prefs_provider.dart';

/// Flattens a settings snapshot into PostHog person properties — shared by
/// the launch-time capture (main.dart) and every in-session change
/// (KaalSettingsNotifier._persist) so both stay in sync automatically.
/// Only setting *choices* (indices/booleans/counts) go out, never user
/// content — e.g. customLabels is a count, not the label text.
Map<String, dynamic> settingsAnalyticsProps(KaalSettingsState s) => {
      'theme': s.theme,
      'accent': s.accent,
      'font': s.font,
      'numberFont': s.numberFont,
      'fontSize': s.fontSize,
      'lineSpacing': s.lineSpacing,
      'layout': s.layout,
      'qnames': s.qnames,
      'lang': s.lang,
      'wallpaperIndex': s.wallpaperIndex,
      'glassOpacity': s.glassOpacity,
      'appBrightness': s.appBrightness,
      'widgetSize': s.widgetSize,
      'widgetOpacity': s.widgetOpacity,
      'customLabelsCount': s.customLabels.length,
      for (final e in s.toggles.entries) 'toggle_${e.key}': e.value,
    };

class KaalSettingsState {
  final int wallpaperIndex;
  // Per-theme wallpaper brightness (dim). Each theme remembers its own value so
  // switching theme immediately restores that theme's brightness. Read the
  // active theme's value via the `wallpaperDim` getter.
  final double dimDark;
  final double dimLight;
  final double dimGlass;
  // Card/surface opacity, 0..1. 0.5 = the designed default; lower = more
  // see-through, higher = more solid backing behind text.
  final double glassOpacity;
  // Settings → Display → Brightness, 0..1 (0 = designed look): lifts the
  // background, cards and secondary text in every theme.
  final double appBrightness;
  // Home-screen widget backing, 0..1, used when the 'widgetGlass' toggle is on
  // (lower = more phone wallpaper shows through).
  final double widgetOpacity;
  final int widgetSize;
  final Map<String, bool> toggles;
  final int theme;
  final int accent;
  final int font;
  final int numberFont;
  final int fontSize;
  final int lineSpacing;
  final int layout;
  final int qnames;
  final int lang;
  // User-created task labels (beyond the fixed work/personal/health/finance/
  // learning presets in edit_task_screen.dart), added via the "+ New" chip.
  final List<String> customLabels;
  // User-typed quadrant names Q1–Q4; '' = built-in name. Always 4 entries.
  final List<String> quadNames;

  // Sensible per-theme brightness defaults: dark stays heavily dimmed, glass
  // medium, light barely washed so the wallpaper reads bright and airy.
  static const defaultDimDark  = 0.85;
  static const defaultDimGlass = 0.70;
  static const defaultDimLight = 0.30;

  const KaalSettingsState({
    this.wallpaperIndex = 0,
    this.dimDark  = defaultDimDark,
    this.dimLight = defaultDimLight,
    this.dimGlass = defaultDimGlass,
    this.glassOpacity = 0.5,
    this.appBrightness = 0.0,
    this.widgetOpacity = 0.35,
    this.widgetSize = 1,
    this.toggles = const {
      'scoreRec':    true, 'quoteSplash': true, 'eodReflect':   true,
      'habits':      true, 'calendar':   true, 'notes':        true, 'inbox':      false,
      'listsGrid':   true, 'quadColors': true,
      'focusPeak':   true, 'focusBrain':  true,
      'calSync':     true, 'gmailSync':   true, 'suggestTasks':  true, 'messages':   true,
      'cloudSync':   true, 'q1Alert':     true, 'q2Nudge':       true, 'reminders':  true,
      'overload':    true, 'q2Neglect':   true,
      'notifTasks':    true, 'notifHabits': true, 'notifGoals':    true,
      'notifCalendar': true, 'notifInbox':  true, 'notifFocus':    true,
      // Do The Next ongoing notification (music-player-style lock-screen card)
      'dtnNotif':      true, 'dtnLockScreen': true,
      // Check off a task or habit right from its notification (also reaches a
      // paired Apple Watch / Wear OS via notification mirroring). Default OFF —
      // opt-in, since it changes what buttons appear on existing notifications.
      'notifQuickActions': false,
      // Forces accent/success/muted text to the theme's plain ink color
      // (black on light, white on dark) instead of accent tints — see
      // KaalThemeData.fromMode.
      'plainText': false,
      // Frosted blur behind glass cards (BackdropFilter).
      'glassBlur': true,
      // Lifts secondary/tertiary text to near-primary ink for legibility
      // over busy wallpapers.
      'contrastText': false,
      // Home-screen widgets: translucent and following the phone's theme and
      // wallpaper colors (on) vs. the app's solid theme backdrop (off).
      'widgetGlass': true,
      // Show icons in the bottom navigation pill. When off, only labels show.
      'navIcons': true,
      // Show text labels under bottom nav icons.
      'navLabels': true,
    },
    this.theme = 3, // System — follows OS light/dark
    this.accent = 0,
    this.font = 0,
    this.numberFont = 0,
    this.fontSize = 1,
    this.lineSpacing = 1,
    this.layout = 1,
    this.qnames = 1,
    this.lang = 0,
    this.customLabels = const [],
    this.quadNames = const ['', '', '', ''],
  });

  // Keys that are opt-in (default OFF). Every other key defaults to true.
  static const _falseDefaults = <String>{
    'wgt_activeFocus', 'wgt_topTask', 'wgt_habitStreak', 'wgt_focusTimer',
    'wgt_todayTasks', 'wgt_goalsProgress', 'wgt_quadSummary', 'wgt_dailyQuote',
    'wgt_activeFocusLg', 'wgt_todayCommand', 'wgt_todayCard', 'wgt_todayCardLock',
    'wgt_doThisNow', 'wgt_doThisNowLock', 'wgt_nextEvent', 'wgt_todaySchedule',
    'wgt_habitCheck', 'wgt_habitsToday', 'wgt_lastNote', 'wgt_recentNotes',
    'wgt_inboxSmall', 'wgt_inboxMed', 'wgt_checklist', 'wgt_lockInline',
    'leftHanded', // checkboxes on the right (default) or left
    'slidesBg', // temporary: compare the intro slides' background in the app
  };
  bool sw(String key) => toggles.containsKey(key) ? toggles[key]! : !_falseDefaults.contains(key);

  static const _wallpapers = [
    KaalWallpaper.ocean,
    KaalWallpaper.aurora3,
    KaalWallpaper.beach,
    KaalWallpaper.nightSky,
    KaalWallpaper.tree,
  ];

  KaalWallpaper get wallpaper =>
      _wallpapers[wallpaperIndex.clamp(0, _wallpapers.length - 1)];

  // Brightness for the currently-active theme (theme: 0=dark, 1=light,
  // 2=glass, 3=system→glass).
  double get wallpaperDim => switch (theme) {
        0 => dimDark,
        1 => dimLight,
        _ => dimGlass,
      };

  KaalSettingsState withToggle(String key, bool value) => KaalSettingsState(
    wallpaperIndex: wallpaperIndex,
    dimDark: dimDark, dimLight: dimLight, dimGlass: dimGlass,
    glassOpacity: glassOpacity, widgetOpacity: widgetOpacity, widgetSize: widgetSize,
    appBrightness: appBrightness,
    toggles: {...toggles, key: value},
    theme: theme, accent: accent, font: font, numberFont: numberFont,
    fontSize: fontSize, lineSpacing: lineSpacing,
    layout: layout, qnames: qnames, lang: lang, customLabels: customLabels,
    quadNames: quadNames,
  );

  KaalSettingsState copyWith({
    int? wallpaperIndex, double? dimDark, double? dimLight, double? dimGlass,
    double? glassOpacity, double? widgetOpacity, int? widgetSize, double? appBrightness,
    int? theme, int? accent, int? font, int? numberFont,
    int? fontSize, int? lineSpacing, int? layout, int? qnames, int? lang,
    List<String>? customLabels, List<String>? quadNames,
  }) => KaalSettingsState(
    wallpaperIndex: wallpaperIndex ?? this.wallpaperIndex,
    dimDark:  dimDark  ?? this.dimDark,
    dimLight: dimLight ?? this.dimLight,
    dimGlass: dimGlass ?? this.dimGlass,
    glassOpacity: glassOpacity ?? this.glassOpacity,
    appBrightness: appBrightness ?? this.appBrightness,
    widgetOpacity: widgetOpacity ?? this.widgetOpacity,
    widgetSize: widgetSize ?? this.widgetSize,
    toggles: toggles,
    theme: theme ?? this.theme,
    accent: accent ?? this.accent,
    font: font ?? this.font,
    numberFont: numberFont ?? this.numberFont,
    fontSize: fontSize ?? this.fontSize,
    lineSpacing: lineSpacing ?? this.lineSpacing,
    layout: layout ?? this.layout,
    qnames: qnames ?? this.qnames,
    lang: lang ?? this.lang,
    customLabels: customLabels ?? this.customLabels,
    quadNames: quadNames ?? this.quadNames,
  );
}

// ── Persistence keys ──────────────────────────────────────────────────────────

class _K {
  static const wallpaper    = 'kaal.wallpaper';
  static const wallpaperDim = 'kaal.wallpaperDim'; // legacy single value (migrated)
  static const dimDark      = 'kaal.wallpaperDim.dark';
  static const dimLight     = 'kaal.wallpaperDim.light';
  static const dimGlass     = 'kaal.wallpaperDim.glass';
  static const glassOpacity = 'kaal.glassOpacity';
  static const appBrightness = 'kaal.appBrightness';
  static const widgetOpacity = 'kaal.widgetOpacity';
  static const widgetSize = 'kaal.widgetSize';
  static const theme        = 'kaal.theme';
  static const accent      = 'kaal.accent';
  static const font        = 'kaal.font';
  static const numberFont  = 'kaal.numberFont';
  static const fontSize    = 'kaal.fontSize';
  static const lineSpacing = 'kaal.lineSpacing';
  static const layout      = 'kaal.layout';
  static const qnames      = 'kaal.qnames';
  static const lang        = 'kaal.lang';
  static const customLabels = 'kaal.customLabels';
  static const quadNames    = 'kaal.quadNames';
  static String toggle(String k) => 'kaal.toggle.$k';
}

// ── Notifier ──────────────────────────────────────────────────────────────────

class KaalSettingsNotifier extends Notifier<KaalSettingsState> {
  SharedPreferences get _p => ref.read(sharedPreferencesProvider);

  @override
  KaalSettingsState build() {
    final p = ref.read(sharedPreferencesProvider);
    const d = KaalSettingsState();

    final Map<String, bool> loadedToggles = {
      for (final e in d.toggles.entries)
        e.key: p.getBool(_K.toggle(e.key)) ?? e.value,
    };

    // Migrate the old single brightness value: if a user had set it before the
    // per-theme split, seed every theme bucket from it as a baseline.
    final legacyDim = p.getDouble(_K.wallpaperDim);
    final quadNames = p.getStringList(_K.quadNames);
    return KaalSettingsState(
      wallpaperIndex: p.getInt(_K.wallpaper)       ?? d.wallpaperIndex,
      dimDark:  p.getDouble(_K.dimDark)  ?? legacyDim ?? d.dimDark,
      // Light always starts at its airy default — the old shared value produced
      // the over-washed light theme this feature fixes.
      dimLight: p.getDouble(_K.dimLight) ?? d.dimLight,
      dimGlass: p.getDouble(_K.dimGlass) ?? legacyDim ?? d.dimGlass,
      glassOpacity: p.getDouble(_K.glassOpacity) ?? d.glassOpacity,
      appBrightness: p.getDouble(_K.appBrightness) ?? d.appBrightness,
      widgetOpacity: p.getDouble(_K.widgetOpacity) ?? d.widgetOpacity,
      widgetSize: p.getInt(_K.widgetSize) ?? d.widgetSize,
      toggles:        loadedToggles,
      theme:          p.getInt(_K.theme)        ?? d.theme,
      accent:         p.getInt(_K.accent)       ?? d.accent,
      font:           p.getInt(_K.font)         ?? d.font,
      numberFont:     p.getInt(_K.numberFont)   ?? d.numberFont,
      fontSize:       p.getInt(_K.fontSize)     ?? d.fontSize,
      lineSpacing:    p.getInt(_K.lineSpacing)  ?? d.lineSpacing,
      layout:         p.getInt(_K.layout)       ?? d.layout,
      qnames:         p.getInt(_K.qnames)       ?? d.qnames,
      lang:           p.getInt(_K.lang)         ?? d.lang,
      customLabels:   p.getStringList(_K.customLabels) ?? d.customLabels,
      quadNames:      quadNames != null && quadNames.length == 4 ? quadNames : d.quadNames,
    );
  }

  void _persist(KaalSettingsState s) {
    _p
      ..setInt(_K.wallpaper,       s.wallpaperIndex)
      ..setDouble(_K.dimDark,      s.dimDark)
      ..setDouble(_K.dimLight,     s.dimLight)
      ..setDouble(_K.dimGlass,     s.dimGlass)
      ..setDouble(_K.glassOpacity, s.glassOpacity)
      ..setDouble(_K.appBrightness, s.appBrightness)
      ..setDouble(_K.widgetOpacity, s.widgetOpacity)
      ..setInt(_K.widgetSize, s.widgetSize)
      ..setInt(_K.theme,           s.theme)
      ..setInt(_K.accent,      s.accent)
      ..setInt(_K.font,        s.font)
      ..setInt(_K.numberFont,  s.numberFont)
      ..setInt(_K.fontSize,    s.fontSize)
      ..setInt(_K.lineSpacing, s.lineSpacing)
      ..setInt(_K.layout,      s.layout)
      ..setInt(_K.qnames,      s.qnames)
      ..setInt(_K.lang,        s.lang)
      ..setStringList(_K.customLabels, s.customLabels)
      ..setStringList(_K.quadNames, s.quadNames);
    for (final e in s.toggles.entries) {
      _p.setBool(_K.toggle(e.key), e.value);
    }
    // Debounced so a slider drag or rapid toggling sends one snapshot, not
    // one request per tick; respects the analytics opt-out via capture()'s
    // own _enabled gate.
    AnalyticsService.instance.captureSettingsSnapshot(settingsAnalyticsProps(s));
  }

  void toggle(String key, bool value) {
    state = state.withToggle(key, value);
    _persist(state);
  }

  void setWallpaper(int i) {
    state = state.copyWith(wallpaperIndex: i);
    _persist(state);
  }

  void setTheme(int i) {
    state = state.copyWith(theme: i);
    _persist(state);
  }

  void setAccent(int i) {
    state = state.copyWith(accent: i);
    _persist(state);
  }

  // Adds a user-typed label (trimmed, lowercased) to the reusable set offered
  // in the task editor's label picker. No-ops on blank/duplicate input.
  void addCustomLabel(String name) {
    final n = name.trim().toLowerCase();
    if (n.isEmpty || state.customLabels.contains(n)) return;
    state = state.copyWith(customLabels: [...state.customLabels, n]);
    _persist(state);
  }

  void setFont(int i) {
    state = state.copyWith(font: i);
    _persist(state);
  }

  void setNumberFont(int i) {
    state = state.copyWith(numberFont: i);
    _persist(state);
  }

  void setFontSize(int i) {
    state = state.copyWith(fontSize: i);
    _persist(state);
  }

  void setLineSpacing(int i) {
    state = state.copyWith(lineSpacing: i);
    _persist(state);
  }

  void setLayout(int i) {
    state = state.copyWith(layout: i);
    _persist(state);
  }

  void setQnames(int i) {
    state = state.copyWith(qnames: i);
    _persist(state);
  }

  // Four names, Q1–Q4; blank restores the built-in name.
  void setQuadNames(List<String> names) {
    assert(names.length == 4);
    state = state.copyWith(quadNames: [for (final n in names) n.trim()]);
    _persist(state);
  }

  Future<void> setLang(int i) async {
    await AppStrings.load(i);
    state = state.copyWith(lang: i);
    _persist(state);
  }

  void setGlassOpacity(double v) {
    state = state.copyWith(glassOpacity: v.clamp(0.0, 1.0));
    _persist(state);
  }

  void setAppBrightness(double v) {
    state = state.copyWith(appBrightness: v.clamp(0.0, 1.0));
    _persist(state);
  }

  void setWidgetOpacity(double v) {
    state = state.copyWith(widgetOpacity: v.clamp(0.0, 1.0));
    _persist(state);
  }

  void setWidgetSize(int size) {
    state = state.copyWith(widgetSize: size.clamp(0, 2).toInt());
    _persist(state);
  }

  // Writes brightness to the active theme's bucket so each theme keeps its own.
  void setWallpaperDim(double v) {
    final c = v.clamp(0.0, 1.0);
    state = switch (state.theme) {
      0 => state.copyWith(dimDark: c),
      1 => state.copyWith(dimLight: c),
      _ => state.copyWith(dimGlass: c),
    };
    _persist(state);
  }
}

final kaalSettingsProvider =
    NotifierProvider<KaalSettingsNotifier, KaalSettingsState>(
  KaalSettingsNotifier.new,
);
