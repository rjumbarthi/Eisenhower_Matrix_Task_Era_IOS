import 'package:flutter/material.dart';

import '../theme/kaal_theme.dart';

/// Card with one level of semantic tint (0x0F fill / 0x33 border), or a plain
/// hairline border when [color] is null. Shared by Progress, Daily quests and
/// How rewards work.
class TintedCard extends StatelessWidget {
  final Widget child;
  final Color? color;
  const TintedCard({super.key, required this.child, this.color});

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: color?.withAlpha(0x0F) ?? Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(width: 0.5, color: color?.withAlpha(0x33) ?? colors.bdr),
      ),
      child: child,
    );
  }
}

class CardSection extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final List<Widget> children;
  const CardSection({super.key, required this.title, this.trailing, required this.children});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return TintedCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text(title, style: TextStyle(fontFamily: t.fontFamily, fontSize: 9, fontWeight: FontWeight.w700,
              letterSpacing: 0.5, color: t.colors.ink3, height: 1)),
          const Spacer(),
          ?trailing,
        ]),
        ...children,
      ]),
    );
  }
}

class LinkRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool inCard;
  const LinkRow({super.key, required this.icon, required this.label, required this.onTap, this.inCard = false});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    final row = Row(children: [
      Icon(icon, size: 16, color: t.colors.ink2),
      const SizedBox(width: 8),
      Expanded(child: Text(label, style: t.type.bodyMedium.copyWith(color: t.colors.ink))),
      Icon(Icons.chevron_right_rounded, size: 18, color: t.colors.ink3),
    ]);
    return Semantics(button: true, child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: inCard ? row : TintedCard(child: row),
    ));
  }
}
