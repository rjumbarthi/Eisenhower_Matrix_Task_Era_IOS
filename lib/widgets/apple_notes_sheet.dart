import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/apple_notes_service.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';
import 'kaal_sheet.dart';
import 'kaal_toggle.dart';

void showAppleNotesSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x8C000000),
      builder: (_) => const _AppleNotesSheet(),
    );

class _AppleNotesSheet extends ConsumerWidget {
  const _AppleNotesSheet();

  static const _steps = [
    'In Shortcuts, tap + and name the shortcut "$appleNotesShortcut".',
    'Add "Find Notes". Choose a folder or limit if you don\'t want them all.',
    'Add "Repeat with Each", using the notes found.',
    'Inside the repeat, add TaskEra\'s "Import Note". For Title pick Repeat Item › Name, for Text pick Repeat Item › Body, and for Created pick Repeat Item › Creation Date.',
    'Run it once and allow access. To keep notes up to date, add a daily automation that runs it immediately.',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = KaalTheme.of(context);
    final colors = t.colors;
    final on = ref.watch(appleNotesProvider);
    TextStyle style(double size, Color c, [FontWeight w = FontWeight.w400]) => TextStyle(
        fontFamily: t.fontFamily, fontSize: size, color: c, fontWeight: w, height: 1.4);

    Widget button(String label, String url, {bool fill = false}) => Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () async {
              try {
                await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
              } catch (_) {} // Shortcuts was removed from this device
            },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: fill ? KaalColors.acc : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(width: 0.5, color: fill ? KaalColors.acc : colors.bdr),
              ),
              child: Text(label,
                  style: style(13, fill ? Colors.white : colors.ink, FontWeight.w600)),
            ),
          ),
        );

    return SafeArea(
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: KaalSheetSurface(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.surf,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(width: 0.5, color: colors.bdr),
            ),
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Expanded(child: Text('Apple Notes', style: style(15, colors.ink, FontWeight.w700))),
                  KaalToggle(value: on, onChanged: ref.read(appleNotesProvider.notifier).setOn),
                ]),
                const SizedBox(height: 4),
                Text(
                    'Copies your Apple notes into TaskEra quietly. Your Apple notes are never changed, and notes you edit or delete in TaskEra stay that way.',
                    style: style(12, colors.ink3)),
                if (on) ...[
                  const SizedBox(height: 14),
                  Text('Apple only shares notes through its Shortcuts app, so set this up once:',
                      style: style(12, colors.ink2, FontWeight.w600)),
                  const SizedBox(height: 6),
                  for (var i = 0; i < _steps.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text('${i + 1}. ${_steps[i]}', style: style(12, colors.ink2)),
                    ),
                  const SizedBox(height: 8),
                  Row(children: [
                    button('Open Shortcuts', 'shortcuts://'),
                    const SizedBox(width: 8),
                    button('Sync now',
                        'shortcuts://run-shortcut?name=${Uri.encodeComponent(appleNotesShortcut)}',
                        fill: true),
                  ]),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
