import 'package:flutter/material.dart';

import '../l10n/app_l10n.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';

// Look-and-feel controls shared by Settings → Display and onboarding's
// "Make it yours" section, so both stay identical.

/// Accent swatches — index matches `_kAccents` in main.dart.
const kAccentSwatches = [Color(0xFF0A84FF), Color(0xFF7FBA00), Color(0xFFFF6B00),
  Color(0xFFBF5AF2), Color(0xFFFF2D55), Color(0xFF00BCD4), Color(0xFF155EEF)];

/// Theme options — index matches `KaalSettingsState.theme`.
const kThemeOptions = ['🌙 Dark', '☀️ Light', '🪟 Glass', '📱 System'];

// ── Segmented option row ──────────────────────────────────────────────────────

class VtRow extends StatelessWidget {
  final String? label;
  final List<String> options;
  final int selected;
  final KaalColors colors;
  final ValueChanged<int> onTap;
  final double optionFontSize;
  final FontWeight optionFontWeight;
  const VtRow({super.key, this.label, required this.options, required this.selected,
    required this.colors, required this.onTap, this.optionFontSize = 10,
    this.optionFontWeight = FontWeight.w600});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 7),
            child: Text(context.tr(label!),
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink2, height: 1)),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (int i = 0; i < options.length; i++)
                Expanded(
                  child: Semantics(button: true, child: GestureDetector(
                    onTap: () => onTap(i),
                    child: Container(
                      margin: EdgeInsets.only(right: i < options.length - 1 ? 3 : 0),
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      decoration: BoxDecoration(
                        color: selected == i ? KaalColors.accBg : colors.surf2,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          width: 0.5,
                          color: selected == i ? const Color(0x4D0A84FF) : colors.bdr0,
                        ),
                      ),
                      child: Text(context.tr(options[i]),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: KaalTheme.of(context).fontFamily,
                            fontSize: optionFontSize, fontWeight: optionFontWeight,
                            color: selected == i ? colors.textOrPlain(KaalColors.acc2) : colors.ink3,
                            height: 1,
                          )),
                    ),
                  )),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

// ── 0..1 slider row ───────────────────────────────────────────────────────────

class DimSliderRow extends StatelessWidget {
  final double value;
  final KaalColors colors;
  final ValueChanged<double> onChanged;
  final String? label; // defaults to the localized "Brightness"
  final String lowGlyph, highGlyph;
  const DimSliderRow({super.key, required this.value, required this.colors, required this.onChanged,
      this.label, this.lowGlyph = '☀', this.highGlyph = '●'});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label != null ? context.tr(label!) : AppL10n.of(context).brightness,
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                  color: colors.ink, height: 1)),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(lowGlyph, style: TextStyle(fontSize: 13, color: colors.ink2)),
              Expanded(
                child: SliderTheme(
                  data: SliderThemeData(
                    trackHeight: 2,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                    activeTrackColor: KaalColors.acc,
                    inactiveTrackColor: colors.bdr0,
                    thumbColor: KaalColors.acc,
                    overlayColor: KaalColors.accBg,
                  ),
                  child: Slider(value: value, min: 0.0, max: 1.0, onChanged: onChanged),
                ),
              ),
              Text(highGlyph, style: TextStyle(fontSize: 11, color: colors.ink2)),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Accent colour swatches ────────────────────────────────────────────────────

class AccentSwatches extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onTap;
  final KaalColors colors;
  const AccentSwatches({super.key, required this.selected, required this.onTap, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(AppL10n.of(context).accentColour,
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink2, height: 1)),
        const SizedBox(height: 10),
        Row(children: [
          for (int i = 0; i < kAccentSwatches.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Semantics(button: true, child: GestureDetector(
                onTap: () => onTap(i),
                child: Container(
                  width: 22, height: 22,
                  decoration: BoxDecoration(
                    color: kAccentSwatches[i],
                    shape: BoxShape.circle,
                    border: selected == i ? Border.all(width: 2, color: colors.ink) : null,
                  ),
                ),
              )),
            ),
        ]),
      ]),
    );
  }
}

// ── Wallpaper picker (Glass theme only) ───────────────────────────────────────

class WallpaperPicker extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onTap;
  final KaalColors colors;
  const WallpaperPicker({super.key, required this.selected, required this.onTap, required this.colors});

  // Order matches KaalSettingsState._wallpapers exactly.
  static const _labels = ['Ocean', 'Aurora', 'Beach', 'Night Sky', 'Tree'];
  static const _paths = [
    'assets/wallpapers/OCEAN.jpg',
    'assets/wallpapers/AURORA.JPG',
    'assets/wallpapers/BEACH.JPG',
    'assets/wallpapers/NightSky.JPG',
    'assets/wallpapers/tree.jpg',
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 108,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemCount: _labels.length,
        itemBuilder: (context, i) {
          final sel = selected == i;
          return Semantics(button: true, child: GestureDetector(
            onTap: () => onTap(i),
            child: SizedBox(
              width: 58,
              child: Column(children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      decoration: BoxDecoration(
                        border: sel ? Border.all(width: 2, color: colors.ink) : Border.all(width: 0.5, color: colors.bdr0),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Image.asset(_paths[i], fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xFF0D0D14))),
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(_labels[i],
                    textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                      fontWeight: sel ? FontWeight.w600 : FontWeight.w400,
                      color: sel ? colors.ink : colors.ink3, height: 1,
                    )),
              ]),
            ),
          ));
        },
      ),
    );
  }
}
