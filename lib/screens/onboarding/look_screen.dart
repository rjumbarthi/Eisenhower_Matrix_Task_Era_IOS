import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_l10n.dart';
import '../../l10n/onboarding_strings.dart';
import '../../routing/routes.dart';
import '../../settings/kaal_settings.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/appearance_controls.dart';
import '../../widgets/wallpaper_background.dart';

/// Onboarding step between the feature slides and "Who are you": just Theme and
/// Font. Everything else (wallpaper, brightness, size, accent) stays in
/// Settings → Display. Changes apply live through [kaalSettingsProvider].
class LookScreen extends ConsumerWidget {
  const LookScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = KaalTheme.of(context);
    final colors = t.colors;
    final l = AppL10n.of(context);
    final s = ref.watch(kaalSettingsProvider);
    final n = ref.read(kaalSettingsProvider.notifier);
    final pad = MediaQuery.paddingOf(context);

    return Stack(
      children: [
        const Positioned.fill(child: WallpaperBackground()),
        Scaffold(
          backgroundColor: Colors.transparent,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(20, pad.top + 28, 20, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(l.welcomeTitle,
                        style: TextStyle(
                            fontFamily: t.fontFamily,
                            fontVariations: const [FontVariation('wght', 700)],
                            fontSize: 30, height: 1.15, color: colors.ink)),
                    const SizedBox(height: 6),
                    Text(l.welcomeSub,
                        style: TextStyle(fontFamily: t.fontFamily, fontSize: 13, height: 1.5, color: colors.ink3)),
                    const SizedBox(height: 22),
                    VtRow(label: l.themeAndAppearance, options: kThemeOptions, selected: s.theme,
                        colors: colors, onTap: n.setTheme),
                    // Same six fonts as Settings, split 3 + 3 so the names fit.
                    VtRow(label: l.fontStyle, options: const ['System', 'Serif', 'Rounded'],
                        selected: s.font, colors: colors, onTap: n.setFont),
                    VtRow(options: const ['Mono', 'Caveat Brush', 'Finger Paint'],
                        selected: s.font - 3, colors: colors, onTap: (i) => n.setFont(i + 3)),
                    const SizedBox(height: 10),
                    Text(context.tr('You can change this anytime in Settings → Display.'),
                        style: TextStyle(fontFamily: t.fontFamily, fontSize: 13, color: colors.ink3)),
                  ]),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(20, 12, 20, pad.bottom + 14),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                Semantics(button: true, child: GestureDetector(
                  onTap: () => context.go(KaalRoutes.onboard),
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(color: KaalColors.acc, borderRadius: BorderRadius.circular(12)),
                    child: Text(l.continueLabel,
                        style: TextStyle(fontFamily: t.fontFamily, fontSize: 15,
                            fontWeight: FontWeight.w700, color: Colors.white)),
                  ),
                )),
                // Skip = the defaults (System theme, System font), even if they were tapped.
                Semantics(button: true, child: GestureDetector(
                  onTap: () {
                    n.setTheme(3);
                    n.setFont(0);
                    context.go(KaalRoutes.onboard);
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Center(
                      child: Text(l.skipForNow,
                          style: TextStyle(fontFamily: t.fontFamily, fontSize: 13,
                              fontWeight: FontWeight.w600, color: colors.ink3)),
                    ),
                  ),
                )),
                ]),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
