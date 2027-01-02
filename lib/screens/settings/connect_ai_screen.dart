import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_config.dart';
import '../../l10n/now.dart';
import '../../services/sync_service.dart';
import '../../settings/kaal_settings.dart';
import '../../settings/prefs_provider.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/add_back_button.dart';
import '../../widgets/kaal_top_bar.dart';
import '../../widgets/wallpaper_background.dart';

/// Gives the address an AI app connects to, after the user accepts that their
/// data goes to that third party.
class ConnectAiScreen extends ConsumerStatefulWidget {
  const ConnectAiScreen({super.key});

  @override
  ConsumerState<ConnectAiScreen> createState() => _ConnectAiScreenState();
}

class _ConnectAiScreenState extends ConsumerState<ConnectAiScreen> {
  static const _key = 'connect_ai_agreed';
  static const _url = '${AppConfig.supabaseUrl}/functions/v1/mcp';
  String? _copied; // which Copy button was last pressed
  static const _manage = 'https://apps.port443.llc/kaal/connect/';

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final prefs = ref.watch(sharedPreferencesProvider);
    final agreed = prefs.getBool(_key) ?? false;
    final body = TextStyle(
        fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15, height: 1.5, color: colors.ink2);

    Widget button(String label, VoidCallback onTap) => Semantics(button: true, child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.symmetric(vertical: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.surf2,
              border: Border.all(color: colors.bdr0),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(label, style: body.copyWith(color: colors.ink, fontWeight: FontWeight.w600)),
          ),
        ));

    Widget copyButton(String label, String value) =>
        button(_copied == value ? trNow('Copied') : label, () {
          Clipboard.setData(ClipboardData(text: value));
          setState(() => _copied = value);
        });
    final prompt = trNow('Use my TaskEra connector. Read my quadrant names and time zone, then my open tasks and habits. Tell me what to focus on today and suggest a quadrant for each inbox task. Ask me before you change anything.');

    return Stack(children: [
      Positioned.fill(
          child: WallpaperBackground(wallpaper: ref.watch(kaalSettingsProvider).wallpaper)),
      Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KaalTopBar(
            title: trNow('Connect AI'),
            leading: AddBackButton(onTap: () => Navigator.of(context).pop()),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
              Text(trNow('Use TaskEra from Claude, ChatGPT and other AI apps.'), style: body),
              const SizedBox(height: 8),
              Text(
                  trNow('The AI app you connect can read, add and edit your tasks, habits, goals, notes and events. It can also read your habit history, focus sessions, quadrant names and time zone. That data goes to its provider, a third party. It cannot delete.'),
                  style: body),
              if (!agreed)
                button(trNow('I agree'), () async {
                  await prefs.setBool(_key, true);
                  try {
                    ref.read(syncServiceProvider).syncAll(); // publishes the AI context
                  } catch (_) {} // no backend (local-only or tests)
                  if (mounted) setState(() {});
                })
              else ...[
                const SizedBox(height: 12),
                Text(trNow('Add this address as a custom connector in your AI app, then sign in and tap Allow.'),
                    style: body),
                const SizedBox(height: 8),
                SelectableText(_url, style: body.copyWith(color: colors.ink)),
                copyButton(trNow('Copy address'), _url),
                const SizedBox(height: 20),
                Text(trNow('Once connected, try this prompt:'), style: body),
                const SizedBox(height: 8),
                SelectableText(prompt, style: body.copyWith(color: colors.ink)),
                copyButton(trNow('Copy prompt'), prompt),
                button(trNow('Manage connected apps'),
                    () => launchUrl(Uri.parse(_manage), mode: LaunchMode.externalApplication)),
              ],
              button(trNow('Use your own API key'), () => Navigator.of(context).pop('keys')),
            ]),
          ),
        ]),
      ),
    ]);
  }
}
