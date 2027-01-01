import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/apple_notes_service.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';
import 'kaal_sheet.dart';
import 'kaal_toggle.dart';
import '../l10n/now.dart';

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
  String _status = '';

  Future<void> _importAll() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = trNow("Reading your notes. A large library can take a few minutes.");
    });
    var status = '';
    try {
      final notes = ref.read(appleNotesProvider.notifier);
      final r = await notes.importAll();
      await notes.setOn(true);
      if (r != null) status = '${r.$1} notes found, ${r.$2} added.';
    } on PlatformException catch (e) {
      status = e.code == 'cancelled' ? '' : e.message ?? trNow("Import failed.");
    } catch (e) {
      status = trfNow("Import failed. {e}", {'e': e});
    }
    if (mounted) setState(() { _busy = false; _status = status; });
  }

  Future<void> _paste() async {
    final ok = await ref.read(appleNotesProvider.notifier).pasteNote();
    if (mounted) setState(() => _status = ok ? trNow("Added to your notes.") : trNow("Nothing copied yet. Copy a note first."));
  }

  static const _shortcutSteps = [
    'Delete the old "$appleNotesShortcut" shortcut if you made one, then tap Open Shortcuts and + for a new one.',
    'Add the action "Find Notes". Leave it without filters to get every note.',
    'Add TaskEra\'s action "Import Apple Notes" right below it. It should read "Import Notes into TaskEra"; if Notes is empty, hold it, choose Select Variable, then tap the Notes result.',
    'Name the shortcut "$appleNotesShortcut" and tap play. Choose Always Allow when asked. It tells you how many notes were sent.',
    'Come back to TaskEra. To stay up to date, add a daily automation in Shortcuts that runs it.',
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
          child: Semantics(button: true, child: GestureDetector(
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
              child: Text(trNow(label),
                  style: style(13, fill ? Colors.white : colors.ink, FontWeight.w600)),
            ),
          )),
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
                  Expanded(child: Text(trNow("Apple Notes"), style: style(15, colors.ink, FontWeight.w700))),
                  KaalToggle(value: on, onChanged: ref.read(appleNotesProvider.notifier).setOn),
                ]),
                const SizedBox(height: 4),
                Text(
                    trNow("Copies your Apple notes into TaskEra quietly. Your Apple notes are never changed, and notes you edit or delete in TaskEra stay that way."),
                    style: style(12, colors.ink3)),
                if (appleNotesDirect) ...[
                  const SizedBox(height: 14),
                  Row(children: [
                    button(_busy ? trNow("Importing…") : on ? trNow("Import again now") : trNow("Import all notes"), _importAll, fill: true),
                  ]),
                  const SizedBox(height: 8),
                  Text(
                      _status.isNotEmpty
                          ? _status
                          : trNow("The first time, click Allow in the folder window, then OK when macOS asks about Notes. After that, notes update while the Notes app is open. Locked notes, pictures and attachments are not copied."),
                      style: style(12, colors.ink2)),
                ] else ...[
                  const SizedBox(height: 14),
                  ValueListenableBuilder<int>(
                    valueListenable: ref.read(appleNotesProvider.notifier).received,
                    builder: (_, n, _) => Text(
                        n == 0 ? trNow("No notes received yet") : trfNow("{n} notes received", {'n': n}),
                        style: style(13, colors.ink, FontWeight.w600)),
                  ),
                  const SizedBox(height: 10),
                  Row(children: [button(trNow("Paste the note I copied"), _paste, fill: true)]),
                  const SizedBox(height: 4),
                  Text(
                      _status.isNotEmpty
                          ? _status
                          : 'Easiest: in Notes open a note, tap Share, and choose TaskEra. It arrives next time you open TaskEra. No Share option? Choose Copy instead, then tap this button.',
                      style: style(12, colors.ink2)),
                  const SizedBox(height: 12),
                  Text(trNow("All notes at once"),
                      style: style(13, colors.ink, FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(trNow("iOS lets apps receive many notes only through the Shortcuts app. Set this up once; it takes about a minute:"),
                      style: style(12, colors.ink2)),
                  const SizedBox(height: 6),
                  for (var i = 0; i < _shortcutSteps.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text('${i + 1}. ${_shortcutSteps[i]}', style: style(12, colors.ink2)),
                    ),
                  const SizedBox(height: 8),
                  Row(children: [
                    button(trNow("Open Shortcuts"), () => open('shortcuts://')),
                    const SizedBox(width: 8),
                    button(trNow("Run my shortcut"),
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
