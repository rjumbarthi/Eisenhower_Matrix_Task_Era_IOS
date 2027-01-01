import '../l10n/now.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_l10n.dart';
import '../l10n/app_strings.dart';
import '../settings/kaal_settings.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';

const kQuadNameMaxLength = 20;

/// Built-in name of quadrant [q] (1–4) for the chosen Covey/Eisenhower set.
String defaultQuadName(KaalSettingsState s, AppStrings l, int q) {
  final covey = s.qnames == 0;
  return switch (q) {
    1 => covey ? l.doNow : l.urgent,
    2 => covey ? l.scheduleLabel : l.important,
    3 => l.delegate,
    _ => covey ? l.eliminate : l.drop,
  };
}

/// Display name of quadrant [q] (1–4): the user's custom name, else the default.
/// Display only — never store or match on it.
String resolveQuadName(KaalSettingsState s, AppStrings l, int q) {
  final custom = s.quadNames[q.clamp(1, 4) - 1];
  return custom.isNotEmpty ? custom : defaultQuadName(s, l, q);
}

extension QuadNameContext on BuildContext {
  // Non-listening read: screens that stay mounted (Focus, Tasks) already watch
  // kaalSettingsProvider; everything else is rebuilt when opened.
  KaalSettingsState get _settings =>
      ProviderScope.containerOf(this, listen: false).read(kaalSettingsProvider);

  /// e.g. "Do Now"
  String quadName(int q) => resolveQuadName(_settings, AppL10n.of(this), q);

  /// e.g. "Q1 · Do Now"
  String quadLabel(int q) => 'Q$q · ${quadName(q)}';
}

Future<void> showEditQuadNames(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const _EditQuadNamesDialog());

class EditQuadNamesButton extends StatelessWidget {
  const EditQuadNamesButton({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: context.tr('Edit quadrant names'),
        child: Semantics(button: true, label: trNow('Edit'), child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => showEditQuadNames(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Icon(Icons.edit_outlined, size: 13,
                color: KaalTheme.of(context).colors.ink3),
          ),
        )),
      );
}

class _EditQuadNamesDialog extends ConsumerStatefulWidget {
  const _EditQuadNamesDialog();

  @override
  ConsumerState<_EditQuadNamesDialog> createState() => _EditQuadNamesDialogState();
}

class _EditQuadNamesDialogState extends ConsumerState<_EditQuadNamesDialog> {
  late final _ctrls = [
    for (final n in ref.read(kaalSettingsProvider).quadNames)
      TextEditingController(text: n),
  ];

  @override
  void dispose() {
    for (final c in _ctrls) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    ref.read(kaalSettingsProvider.notifier)
        .setQuadNames([for (final c in _ctrls) c.text]);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = KaalTheme.of(context);
    final s = ref.watch(kaalSettingsProvider);
    final l = AppL10n.of(context);
    const quadColors = [KaalColors.q1, KaalColors.q2, KaalColors.q3, KaalColors.q4];
    TextStyle style(Color c, {double size = 14, FontWeight w = FontWeight.w400}) =>
        TextStyle(fontFamily: theme.fontFamily, fontSize: size, fontWeight: w, color: c);
    OutlineInputBorder border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(width: 0.5, color: c));
    Widget action(String label, Color c, VoidCallback onTap) => TextButton(
        onPressed: onTap, child: Text(context.tr(label), style: style(c, w: FontWeight.w700)));

    // Fixed-dark dialog, same as the "New label" one in edit_task_screen.
    return AlertDialog(
      backgroundColor: const Color(0xFF1C1C1E),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text(context.tr('Edit quadrant names'),
          style: style(Colors.white, size: 15, w: FontWeight.w700)),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 4; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i < 3 ? 10 : 0),
              child: Row(children: [
                SizedBox(width: 30, child: Text('Q${i + 1}',
                    style: style(theme.colors.plainText ? Colors.white : quadColors[i],
                        size: 13, w: FontWeight.w700))),
                Expanded(
                  child: TextField(
                    controller: _ctrls[i],
                    maxLength: kQuadNameMaxLength,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: i < 3 ? TextInputAction.next : TextInputAction.done,
                    style: style(Colors.white),
                    onSubmitted: i < 3 ? null : (_) => _save(),
                    decoration: InputDecoration(
                      hintText: defaultQuadName(s, l, i + 1),
                      hintStyle: style(const Color(0xFF8E8E93), size: 13),
                      counterText: '',
                      enabledBorder: border(const Color(0x40FFFFFF)),
                      focusedBorder: border(KaalColors.acc),
                      isDense: true,
                      contentPadding: const EdgeInsets.all(10),
                    ),
                  ),
                ),
              ]),
            ),
        ]),
      ),
      actions: [
        action('Reset', const Color(0xFF8E8E93), () {
          for (final c in _ctrls) {
            c.clear();
          }
        }),
        action('Cancel', const Color(0xFF8E8E93), () => Navigator.pop(context)),
        action('Save', theme.colors.plainText ? Colors.white : KaalColors.acc2, _save),
      ],
    );
  }
}
