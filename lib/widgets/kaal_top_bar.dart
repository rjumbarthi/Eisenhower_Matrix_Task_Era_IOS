import 'dart:math' show max;
import 'package:flutter/material.dart';
import '../theme/kaal_theme.dart';

// Primary top bar. NO BackdropFilter — wallpaper shows through directly.
// Padding: left=16, top=max(12,safeArea), right=4, bottom=4.
// Row1: title (Fraunces 600 23sp) + right-side action icons.
// Row2 (optional): subtitle (Inter 400 11sp). Gap between rows = 1px, to content 0.5px.
class KaalTopBar extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? subtitleOnTap;

  // Right-side icons. Wrap each in TopIcoButton before passing.
  final List<Widget> actions;
  final Widget? bottomRow;
  final double bottomPadding;

  // Sub-screens with a parent tab use a smaller title (15sp) and hide actions.
  final bool isSubScreen;

  // Optional left-side widget (e.g. back button). When provided, left padding
  // shrinks from 16 → 4 so the widget sits flush with the screen edge.
  final Widget? leading;

  const KaalTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.subtitleOnTap,
    this.actions = const [],
    this.bottomRow,
    this.bottomPadding = 0.5,
    this.isSubScreen = false,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final safeTop = MediaQuery.of(context).padding.top;
    final topPad = max(12.0, safeTop);
    final colors = KaalTheme.of(context).colors;
    final type = KaalTheme.of(context).type;

    final titleStyle = isSubScreen
        ? type.section.copyWith(color: colors.ink)
        : type.topBarTitle.copyWith(color: colors.ink);

    // When a leading widget is present shift left padding to 4 so the 38px
    // hit-area sits flush with the edge (mirrors edit_profile_screen pattern).
    final leftPad = leading != null ? 4.0 : 16.0;

    return Container(
      color: Colors.transparent,
      padding: EdgeInsets.fromLTRB(leftPad, topPad, 4, bottomPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 4)],
              Expanded(
                child: Text(title, style: titleStyle, maxLines: 1),
              ),
              if (actions.isNotEmpty && !isSubScreen)
                _ActionsRow(actions: actions),
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 1),
            // Indent subtitle to align under the title when leading is present.
            Padding(
              padding: EdgeInsets.only(left: leading != null ? 42.0 : 0),
              child: GestureDetector(
                onTap: subtitleOnTap,
                behavior: subtitleOnTap == null ? HitTestBehavior.deferToChild : HitTestBehavior.opaque,
                child: Text(
                  subtitle!,
                  style: type.topBarSubtitle.copyWith(color: colors.ink2),
                ),
              ),
            ),
          ],
          if (bottomRow != null) ...[
            const SizedBox(height: 0.5),
            bottomRow!,
          ],
        ],
      ),
    );
  }
}

class _ActionsRow extends StatelessWidget {
  final List<Widget> actions;
  const _ActionsRow({required this.actions});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < actions.length; i++) ...[
            if (i > 0) const SizedBox(width: 7),
            actions[i],
          ],
          const SizedBox(width: 4), // right padding inside actions row
        ],
      ),
    );
  }
}
