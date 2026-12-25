import 'dart:math' show max;
import 'package:flutter/material.dart';
import '../theme/kaal_theme.dart';

// Primary top bar. NO BackdropFilter — wallpaper shows through directly.
// Padding: left=16, top=max(12,safeArea), right=4, bottom=4.
// Row1: title (Fraunces 600 23sp) + right-side action icons.
// Row2 (optional): subtitle (Inter 400 11sp). Gap between rows = 3px, to content 4px.
class KaalTopBar extends StatelessWidget {
  static const _leadingWidth = 42.0; // FocusTopBtn
  final String title;
  final String? subtitle;
  final VoidCallback? subtitleOnTap;

  // Right-side icons. Wrap each in TopIcoButton before passing.
  final List<Widget> actions;
  final Widget? bottomRow;
  final double bottomPadding;
  final double rightPadding;
  final double? contentInset;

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
    this.bottomPadding = 4,
    this.rightPadding = 4,
    this.contentInset,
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
    // height 1.1: the font's default line box otherwise adds a visible gap under the title.
    final subStyle = type.topBarSubtitle.copyWith(color: colors.ink2, height: 1.1);

    // When a leading widget is present shift left padding to 4 so the 38px
    // hit-area sits flush with the edge (mirrors edit_profile_screen pattern).
    final leftPad = leading != null ? 4.0 : 16.0;

    Widget subtitleText() => GestureDetector(
          onTap: subtitleOnTap,
          behavior: subtitleOnTap == null ? HitTestBehavior.deferToChild : HitTestBehavior.opaque,
          child: Text(subtitle!, style: subStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
        );

    // contentInset: subtitle and bottomRow start at this x instead of under the title
    // (the calendar lines them up with its weekday header).
    final inset = contentInset;
    final stacked = inset != null && subtitle != null;

    final titleText = Text(title, style: titleStyle, maxLines: 1);

    return Container(
      color: Colors.transparent,
      padding: EdgeInsets.fromLTRB(leftPad, topPad, rightPadding, bottomPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // One line: leading icon, title and actions share a 40px row, so their centers
          // match. The subtitle gets its own full-width line under the title.
          Align(
            alignment: Alignment.topLeft,
            // Trim the empty band under the title so the subtitle follows it closely.
            heightFactor: stacked ? 0.8 : (subtitle == null ? 1 : 0.875),
            child: Row(
              children: [
                if (leading != null) ...[
                  SizedBox(width: _leadingWidth, height: 40, child: Center(child: leading)),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: SizedBox(
                      height: 40,
                      child: Align(alignment: Alignment.centerLeft, child: titleText)),
                ),
                if (actions.isNotEmpty && !isSubScreen)
                  _ActionsRow(actions: actions),
              ],
            ),
          ),
          if (subtitle != null)
            Padding(
              padding: EdgeInsets.only(
                  left: stacked
                      ? max(0.0, inset - leftPad)
                      : (leading != null ? _leadingWidth + 4 : 0)),
              child: Align(alignment: Alignment.centerLeft, child: subtitleText()),
            ),
          if (bottomRow != null)
            Padding(
              padding: EdgeInsets.only(top: 0.5, left: inset == null ? 0 : max(0.0, inset - leftPad)),
              child: bottomRow!,
            ),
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
