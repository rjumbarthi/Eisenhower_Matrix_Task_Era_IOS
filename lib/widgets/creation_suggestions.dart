import 'package:flutter/material.dart';
import '../theme/kaal_theme.dart';

/// Compact tap-to-fill titles collected from the user's existing records.
class CreationSuggestions extends StatelessWidget {
  const CreationSuggestions({
    super.key,
    required this.titles,
    required this.onSelected,
  });

  final List<String> titles;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final values = titles
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .take(6)
        .toList();
    if (values.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final title in values)
              Padding(
                padding: const EdgeInsets.only(right: 7),
                child: ActionChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: () => onSelected(title),
                  backgroundColor: colors.glassChip,
                  side: BorderSide(color: colors.bdr),
                  labelStyle: TextStyle(
                    fontFamily: KaalTheme.of(context).fontFamily,
                    fontSize: 12,
                    color: colors.ink,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
