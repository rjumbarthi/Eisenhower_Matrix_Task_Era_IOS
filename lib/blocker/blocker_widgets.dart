import 'package:flutter/material.dart';

import '../l10n/app_l10n.dart';
import '../theme/kaal_shape.dart';
import '../theme/kaal_theme.dart';
import '../widgets/kaal_sheet.dart';
import '../widgets/kaal_toggle.dart';

TextStyle blockerText(BuildContext c, double size, {Color? color, FontWeight? weight}) => TextStyle(
      fontFamily: KaalTheme.of(c).fontFamily,
      fontSize: size,
      fontWeight: weight,
      color: color ?? KaalTheme.of(c).colors.ink,
      height: 1.25,
    );

class BlockerCard extends StatelessWidget {
  final List<Widget> children;
  const BlockerCard({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      decoration: BoxDecoration(
        color: colors.surf,
        border: Border.all(color: colors.bdr, width: 0.5),
        borderRadius: KaalShape.card,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

/// A transparent row: title, optional detail, optional control on the right.
class BlockerRow extends StatelessWidget {
  final String title;
  final String? detail;
  final Widget? trailing;
  final VoidCallback? onTap;
  const BlockerRow(this.title, {super.key, this.detail, this.trailing, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    return Semantics(button: true, child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: blockerText(context, 13)),
              if (detail != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(detail!, style: blockerText(context, 11, color: colors.ink3)),
                ),
            ]),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ]),
      ),
    ));
  }
}

class BlockerSwitchRow extends StatelessWidget {
  final String title;
  final String? detail;
  final bool value;
  final ValueChanged<bool> onChanged;
  const BlockerSwitchRow(this.title, {super.key, this.detail, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => BlockerRow(title,
      detail: detail, onTap: () => onChanged(!value), trailing: KaalToggle(value: value, onChanged: onChanged));
}

class BlockerChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const BlockerChip(this.label, {super.key, this.selected = false, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    return Semantics(button: true, child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(11, 7, 11, 7),
        decoration: BoxDecoration(
          color: selected ? colors.accent.withAlpha(0x33) : colors.surf2,
          border: Border.all(color: selected ? colors.accent : colors.bdr0),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label, style: blockerText(context, 12)),
      ),
    ));
  }
}

/// − value + control for minutes, times and reel counts.
class BlockerStepper extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onLess, onMore;
  const BlockerStepper(this.label, {super.key, required this.value, required this.onLess, required this.onMore});

  @override
  Widget build(BuildContext context) => BlockerRow(label,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        BlockerChip('−', onTap: onLess),
        SizedBox(width: 68, child: Text(value, textAlign: TextAlign.center, style: blockerText(context, 13))),
        BlockerChip('+', onTap: onMore),
      ]));
}

Future<T?> showBlockerSheet<T>(BuildContext context, WidgetBuilder builder) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.85, maxWidth: 480),
          child: KaalSheetSurface(
            child: Material(
              color: KaalTheme.of(c).colors.surf,
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  child: builder(c),
                ),
              ),
            ),
          ),
        ),
      ),
    );

/// Multi-select app list. Returns the chosen packages, or null if dismissed.
Future<List<String>?> pickApps(BuildContext context, Map<String, String> apps, List<String> selected) {
  final chosen = {...selected};
  const social = ['instagram', 'youtube', 'tiktok', 'musically', 'trill', 'facebook', 'snapchat', 'twitter', 'reddit', 'linkedin'];
  bool isSocial(String pkg) => social.any(pkg.contains);
  final sorted = apps.entries.toList()
    ..sort((a, b) => isSocial(a.key) != isSocial(b.key)
        ? (isSocial(a.key) ? -1 : 1)
        : a.value.toLowerCase().compareTo(b.value.toLowerCase()));
  return showBlockerSheet<List<String>>(
    context,
    (context) => StatefulBuilder(
      builder: (context, setState) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(context.tr('Choose apps'), style: blockerText(context, 16, weight: FontWeight.w700))),
          BlockerChip(context.tr('Done'), selected: true, onTap: () => Navigator.pop(context, chosen.toList())),
        ]),
        const SizedBox(height: 8),
        for (final a in sorted)
          BlockerSwitchRow(a.value,
              value: chosen.contains(a.key),
              onChanged: (on) => setState(() => on ? chosen.add(a.key) : chosen.remove(a.key))),
      ]),
    ),
  );
}
