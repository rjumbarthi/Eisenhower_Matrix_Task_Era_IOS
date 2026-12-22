import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/kaal_theme.dart';
import 'add_back_button.dart';

/// Focus-branch sub-screen header: back chevron + numbers-font title +
/// subtitle. Extracted verbatim from the Goals screen.
class KaalSubHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget? trailing;
  const KaalSubHeader({super.key, required this.title, required this.subtitle, this.trailing});

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 6),
      child: Row(
        children: [
          AddBackButton(onTap: () => context.pop()),
          const SizedBox(width: 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                style: TextStyle(
                  fontFamily: KaalTheme.of(context).type.numberFontFamily,
                  fontVariations: const [FontVariation('wght', 600)],
                  fontSize: 19,
                  letterSpacing: -0.5,
                  color: colors.ink,
                  height: 1.1,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily,
                  fontSize: 12,
                  color: colors.ink3,
                  height: 1.1,
                ),
              ),
            ],
          ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
