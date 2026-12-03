import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

class _AppleNotesSheet extends ConsumerStatefulWidget {
  const _AppleNotesSheet();

  @override
  ConsumerState<_AppleNotesSheet> createState() => _AppleNotesSheetState();
}

class _AppleNotesSheetState extends ConsumerState<_AppleNotesSheet> {
  bool _busy = false;
  bool _steps = false;
  String _status = '';

  Future<void> _importAll() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = 'Reading your notes. A large library can take a few minutes.';
    });
    var status = '';
    try {
      final notes = ref.read(appleNotesProvider.notifier);
      final r = await notes.importAll();
      await notes.setOn(true);
      if (r != null) status = '${r.$1} notes found, ${r.$2} added.';
    } on PlatformException catch (e) {
      status = e.code == 'cancelled' ? '' : e.message ?? 'Import failed.';
    } catch (e) {
      status = 'Import failed. $e';
    }
    if (mounted) setState(() { _busy = false; _status = status; });
  }

  static const _shortcutSteps = [
    'In Shortcuts, tap + and name the shortcut "$appleNotesShortcut".',
    'Add "Find Notes". Choose a folder or limit if you don\'t want them all.',
    'Add "Repeat with Each", using the notes found.',
    'Inside the repeat, add TaskEra\'s "Import Note". For Title pick Repeat Item › Name, for Text pick Repeat Item › Body, and for Created pick Repeat Item › Creation Date.',
    'Run it once and allow access. To keep notes up to date, add a daily automation that runs it immediately.',
  ];

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    final colors = t.colors;
    final on = ref.watch(appleNotesProvider);
    TextStyle style(double size, Color c, [FontWeight w = FontWeight.w400]) => TextStyle(
        fontFamily: t.fontFamily, fontSize: size, color: c, fontWeight: w, height: 1.4);

    Future<void> open(String url) async {
      try {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      } catch (_) {} // Shortcuts was removed from this device
    }

    Widget button(String label, VoidCallback onTap, {bool fill = false}) => Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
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
                if (appleNotesDirect) ...[
                  const SizedBox(height: 14),
                  Row(children: [
                    button(_busy ? 'Importing…' : on ? 'Import again now' : 'Import all notes', _importAll, fill: true),
                  ]),
                  const SizedBox(height: 8),
                  Text(
                      _status.isNotEmpty
                          ? _status
                          : 'The first time, click Allow in the folder window, then OK when macOS asks about Notes. After that, notes update while the Notes app is open. Locked notes, pictures and attachments are not copied.',
                      style: style(12, colors.ink2)),
                ] else ...[
                  const SizedBox(height: 14),
                  Text('Import from your Mac',
                      style: style(13, colors.ink, FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                      'Open TaskEra on a Mac signed in to the same iCloud and TaskEra accounts, then choose Settings › Calendar & Inbox › Apple Notes › Import all notes. They appear here when TaskEra syncs.',
                      style: style(12, colors.ink2)),
                  const SizedBox(height: 12),
                  Semantics(
                    button: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _steps = !_steps),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(_steps ? 'Hide steps' : 'No Mac? Use Apple Shortcuts',
                            style: style(12, colors.ink2, FontWeight.w600)),
                      ),
                    ),
                  ),
                ],
                if (_steps) ...[
                  Text('Apple does not let apps read Notes on iPhone or iPad, but a shortcut you make can send them. Set it up once, then turn on the switch above:',
                      style: style(12, colors.ink2)),
                  const SizedBox(height: 6),
                  for (var i = 0; i < _shortcutSteps.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text('${i + 1}. ${_shortcutSteps[i]}', style: style(12, colors.ink2)),
                    ),
                  const SizedBox(height: 8),
                  Row(children: [
                    button('Open Shortcuts', () => open('shortcuts://')),
                    const SizedBox(width: 8),
                    button('Run my shortcut',
                        () => open('shortcuts://run-shortcut?name=${Uri.encodeComponent(appleNotesShortcut)}'),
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
