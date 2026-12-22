import 'package:flutter/material.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_shape.dart';
import '../theme/kaal_theme.dart';

/// Track, border and thumb colors for a switch, from the active theme so it reads on
/// light, dark, glass and system (resolved). Every state has a border so a translucent track
/// never disappears into a busy wallpaper; on = accent fill + white thumb, off = neutral
/// ink-tinted fill + a thumb that contrasts with it.
({Color track, Color border, Color thumb}) kaalSwitchColors(KaalColors c, bool on) {
  final darkTheme = c.ink.computeLuminance() > 0.5; // light ink = dark/glass theme
  if (on) return (track: c.accent, border: Color.alphaBlend(c.ink.withAlpha(0x55), c.accent), thumb: Colors.white);
  return (
    track: c.ink.withAlpha(darkTheme ? 0x40 : 0x2E),
    border: c.ink.withAlpha(darkTheme ? 0x8C : 0x66),
    thumb: darkTheme ? Colors.white : c.appBg,
  );
}

class KaalToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;

  const KaalToggle({super.key, required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final sw = kaalSwitchColors(colors, value);
    return GestureDetector(
      onTap: () => onChanged?.call(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 32,
        height: 17,
        decoration: BoxDecoration(
          color: sw.track,
          borderRadius: KaalShape.switchTrack,
          border: Border.all(width: 1, color: sw.border),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 200),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: _Thumb(color: sw.thumb),
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  final Color color;
  const _Thumb({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 13,
      height: 13,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
    );
  }
}
