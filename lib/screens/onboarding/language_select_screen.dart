import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_l10n.dart';
import '../../routing/routes.dart';
import '../../settings/app_launch_prefs.dart';
import '../../settings/prefs_provider.dart';
import '../../settings/kaal_settings.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/wallpaper_background.dart';

// First-launch language picker (Flutter-only — no prototype PNG).
// Shown once on a fresh install, before the quote splash and sign-in, so every
// following screen is already in the user's language. Preselects the device
// language; tapping a row applies it live (title + button re-localize).
// Later changes happen in Settings → Display → Language.

class LanguageSelectScreen extends ConsumerStatefulWidget {
  const LanguageSelectScreen({super.key});

  @override
  ConsumerState<LanguageSelectScreen> createState() => _LanguageSelectScreenState();
}

class _LanguageSelectScreenState extends ConsumerState<LanguageSelectScreen> {
  // Same index order as AppStrings / _kLocales in main.dart.
  static const _langs = [
    ('en', 'English',    'English'),
    ('ja', '日本語',      'Japanese'),
    ('de', 'Deutsch',    'German'),
    ('ko', '한국어',      'Korean'),
    ('fr', 'Français',   'French'),
    ('zh', '中文',        'Chinese'),
    ('es', 'Español',    'Spanish'),
    ('pt', 'Português',  'Portuguese'),
    ('it', 'Italiano',   'Italian'),
    ('nl', 'Nederlands', 'Dutch'),
    ('ar', 'العربية',     'Arabic'),
  ];

  @override
  void initState() {
    super.initState();
    // Preselect the device language (falls back to English). Deferred so we
    // don't mutate a provider during the first build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(kaalSettingsProvider.notifier).setLang(_deviceLangIndex());
    });
  }

  int _deviceLangIndex() {
    for (final locale in WidgetsBinding.instance.platformDispatcher.locales) {
      final i = _langs.indexWhere((l) => l.$1 == locale.languageCode);
      if (i >= 0) return i;
    }
    return 0;
  }

  Future<void> _continue() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await AppLaunchPrefs.markLanguageChosen(prefs);
    if (!mounted) return;
    context.go(AppLaunchPrefs.onboardingDone(prefs) ? KaalRoutes.quote : AppLaunchPrefs.firstRunRoute(prefs));
  }

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final font = KaalTheme.of(context).fontFamily;
    final l = AppL10n.of(context);
    final selected = ref.watch(kaalSettingsProvider).lang;
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;

    return Stack(
      children: [
        const Positioned.fill(child: WallpaperBackground()),
        Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 28, 18, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 56,
                            height: 56,
                            decoration: const BoxDecoration(shape: BoxShape.circle),
                            clipBehavior: Clip.antiAlias,
                            child: Image.asset('assets/logo/taskera_icon_glass.png', fit: BoxFit.cover),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l.chooseLanguage,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: font,
                            fontVariations: const [FontVariation('wght', 700)],
                            fontSize: 24,
                            color: colors.ink,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Container(
                          decoration: BoxDecoration(
                            color: colors.surf2,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(width: 0.5, color: colors.bdr0),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              for (var i = 0; i < _langs.length; i++) ...[
                                if (i > 0) Divider(height: 0.5, thickness: 0.5, color: colors.bdr),
                                _LangRow(
                                  native: _langs[i].$2,
                                  english: _langs[i].$3,
                                  selected: selected == i,
                                  colors: colors,
                                  onTap: () => ref.read(kaalSettingsProvider.notifier).setLang(i),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(18, 12, 18, safeBottom + 14),
                  child: GestureDetector(
                    onTap: _continue,
                    child: Container(
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: KaalColors.acc,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        l.continueLabel,
                        style: TextStyle(fontFamily: font, fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _LangRow extends StatelessWidget {
  final String native;
  final String english;
  final bool selected;
  final KaalColors colors;
  final VoidCallback onTap;
  const _LangRow({
    required this.native,
    required this.english,
    required this.selected,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final font = KaalTheme.of(context).fontFamily;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        color: Colors.transparent, // children never carry a tint (one level per card)
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Text(native, style: TextStyle(
                fontFamily: font, fontSize: 15, fontWeight: FontWeight.w600,
                color: selected ? colors.textOrPlain(KaalColors.acc2) : colors.ink, height: 1.1)),
            ),
            if (native != english)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                child: Text(english, style: TextStyle(fontFamily: font, fontSize: 12, color: colors.ink3)),
              ),
            SizedBox(
              width: 20,
              child: selected
                  ? Icon(Icons.check_rounded, size: 20, color: colors.textOrPlain(KaalColors.acc2))
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
