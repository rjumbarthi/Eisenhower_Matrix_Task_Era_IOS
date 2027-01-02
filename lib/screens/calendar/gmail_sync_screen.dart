import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../data/providers/feature_flags_provider.dart';
import '../../data/providers/integrations_provider.dart';
import '../../l10n/app_l10n.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/add_back_button.dart';
import '../../widgets/google_access_sheet.dart';
import '../../l10n/now.dart';

class GmailSyncScreen extends ConsumerStatefulWidget {
  const GmailSyncScreen({super.key});

  @override
  ConsumerState<GmailSyncScreen> createState() => _GmailSyncScreenState();
}

class _GmailSyncScreenState extends ConsumerState<GmailSyncScreen> {
  bool _connected  = false;
  bool _connecting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ref.read(integrationsProvider.notifier).checkStatus();
      if (mounted) {
        setState(() => _connected = ref.read(integrationsProvider).gmailConnected);
      }
    });
  }

  Future<void> _connect() async {
    if (!ref.read(gmailEnabledProvider)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(trNow("Gmail sync — coming soon in the next update.")),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ));
      return;
    }
    if (!await confirmGoogleAccess(context, GoogleAccess.gmail) || !mounted) return;
    setState(() => _connecting = true);
    try {
      final ok = await ref.read(integrationsProvider.notifier).connectGmail();
      if (mounted) setState(() { _connected = ok; _connecting = false; });
      if (mounted && !ok) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(trNow("Could not connect — no token received.")),
          duration: Duration(seconds: 2),
        ));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _connecting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(trfNow("Gmail connect failed: {e}", {'e': e})), backgroundColor: Color(0xFFFF453A), duration: Duration(seconds: 2)),
        );
      }
    }
  }

  Future<void> _disconnect() async {
    await ref.read(integrationsProvider.notifier).disconnectGmail();
    if (mounted) setState(() => _connected = false);
  }

  static final _settingLabels = [
    trNow("Scan Inbox only"),
    trNow("Skip Promotions & Spam"),
    'Auto-parse dates & deadlines',
    trNow("Require approval before creating tasks"),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final gmailEnabled = ref.watch(gmailEnabledProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Sub-bar
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 6),
          child: Row(
            children: [
              AddBackButton(onTap: () => context.pop()),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(AppL10n.of(context).gmailSync, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontVariations: [FontVariation('wght', 600)], fontSize: 19, letterSpacing: -0.5, color: colors.ink, height: 1.1)),
                    Text(trNow("Full email-to-task pipeline"), style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3, height: 1.2)),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(12, 0, 12, MediaQuery.of(context).padding.bottom + 24),
            children: [
              // Gmail connection card
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                decoration: BoxDecoration(
                  color: _connected ? const Color(0x144285F4) : const Color(0x0D4285F4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(width: 0.5, color: const Color(0x404285F4)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        _GmailLogo(),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_connected ? 'Gmail' : trNow("Connect Gmail"),
                                  style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15, fontWeight: FontWeight.w600, color: colors.ink, height: 1.2)),
                              Text(_connected
                                      ? '● ${trNow('Connected · Syncs every 15 min · 5 min in-app')}'
                                      : (gmailEnabled ? '○ ${trNow('Not connected')}' : '○ ${trNow('Coming soon')}'),
                                  style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
                                      color: _connected ? colors.successFg : colors.ink3)),
                              if (_connected && ref.watch(integrationsProvider).gmailEmail != null)
                                Text(ref.watch(integrationsProvider).gmailEmail!,
                                    maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink2)),
                            ],
                          ),
                        ),
                        if (_connected)
                          Semantics(button: true, child: GestureDetector(
                            onTap: _disconnect,
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(9, 4, 9, 4),
                              decoration: BoxDecoration(color: const Color(0x1AFF453A), borderRadius: BorderRadius.circular(6)),
                              child: Text(AppL10n.of(context).disconnect, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.textOrPlain(const Color(0xFFFF6B6B)))),
                            ),
                          )),
                      ],
                    ),
                    if (_connected) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _StatCell(value: '0', label: AppL10n.of(context).emailsScanned, valueColor: colors.ink),
                          Container(width: 0.5, height: 32, color: colors.bdr),
                          _StatCell(value: '0',  label: AppL10n.of(context).tasksCreated,  valueColor: KaalColors.acc2),
                          Container(width: 0.5, height: 32, color: colors.bdr),
                          _StatCell(value: '0',  label: AppL10n.of(context).pendingReview, valueColor: colors.successFg),
                        ],
                      ),
                    ] else ...[
                      const SizedBox(height: 10),
                      Semantics(button: true, child: GestureDetector(
                        onTap: _connecting ? null : _connect,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(color: KaalColors.acc, borderRadius: BorderRadius.circular(8)),
                          alignment: Alignment.center,
                          child: _connecting
                              ? const SizedBox(width: 14, height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : Text(gmailEnabled ? trfNow("{connect} Gmail", {'connect': AppL10n.of(context).connect}) : trNow("Coming soon"),
                                  style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
                        ),
                      )),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Pending — only when connected; no fake previews.
              if (_connected) ...[
                Text(AppL10n.of(context).pendingApproval.toUpperCase(),
                  style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: colors.ink3)),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                  decoration: BoxDecoration(
                    color: const Color(0x0D7FBA00),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(width: 0.5, color: const Color(0x407FBA00)),
                  ),
                  child: Text(trNow("Extracted tasks will appear here after your next sync."),
                      style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink3, height: 1.4)),
                ),
                const SizedBox(height: 14),
              ],
              // Sync settings
              Text(AppL10n.of(context).syncSettings.toUpperCase(),
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: colors.ink3)),
              const SizedBox(height: 8),
              _SettingsCard(labels: _settingLabels, colors: colors),
            ],
          ),
        ),
      ],
    );
  }
}

class _GmailLogo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32, height: 32,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), color: Colors.white),
      padding: const EdgeInsets.all(4),
      child: CustomPaint(painter: _GmailPainter()),
    );
  }
}

class _GmailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    paint.color = const Color(0xFFEA4335);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width * 0.5, size.height * 0.5), paint);
    paint.color = const Color(0xFF4285F4);
    canvas.drawRect(Rect.fromLTWH(size.width * 0.5, 0, size.width * 0.5, size.height * 0.5), paint);
    paint.color = const Color(0xFFEA4335);
    canvas.drawRect(Rect.fromLTWH(0, size.height * 0.5, size.width * 0.5, size.height * 0.5), paint);
    paint.color = const Color(0xFF34A853);
    canvas.drawRect(Rect.fromLTWH(size.width * 0.5, size.height * 0.5, size.width * 0.5, size.height * 0.5), paint);
  }

  @override
  bool shouldRepaint(_GmailPainter old) => false;
}

class _StatCell extends StatelessWidget {
  final String value, label;
  final Color valueColor;
  const _StatCell({required this.value, required this.label, required this.valueColor});

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    return Expanded(
      child: Column(
        children: [
          Text(value, style: TextStyle(fontFamily: KaalTheme.of(context).type.numberFontFamily, fontSize: 19, fontWeight: FontWeight.w700, color: colors.textOrPlain(valueColor), height: 1)),
          const SizedBox(height: 2),
          Text(trNow(label), textAlign: TextAlign.center, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, color: colors.labelMuted)),
        ],
      ),
    );
  }
}

class _SettingsCard extends StatefulWidget {
  final List<String> labels;
  final KaalColors colors;
  const _SettingsCard({required this.labels, required this.colors});

  @override
  State<_SettingsCard> createState() => _SettingsCardState();
}

class _SettingsCardState extends State<_SettingsCard> {
  final List<bool> _on = [true, true, true, true];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
      decoration: BoxDecoration(
        color: widget.colors.surf2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(width: 0.5, color: widget.colors.bdr0),
      ),
      child: Column(
        children: [
          for (int i = 0; i < widget.labels.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                border: i < widget.labels.length - 1
                    ? Border(bottom: BorderSide(width: 0.5, color: widget.colors.bdr))
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: Text(widget.labels[i], style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: widget.colors.ink2))),
                  _Toggle(value: _on[i], onChanged: (v) => setState(() => _on[i] = v)),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(AppL10n.of(context).neverAutoSendEmails, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: widget.colors.ink3)),
                Container(
                  padding: const EdgeInsets.fromLTRB(7, 2, 7, 2),
                  decoration: BoxDecoration(color: const Color(0x1A9FCD44), borderRadius: BorderRadius.circular(4)),
                  child: Text(AppL10n.of(context).alwaysOn, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: widget.colors.successFg)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const _Toggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Semantics(toggled: value, child: GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 36, height: 21,
        decoration: BoxDecoration(
          color: value ? KaalColors.acc : const Color(0x33FFFFFF),
          borderRadius: BorderRadius.circular(11),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 200),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2.5),
            child: Container(width: 16, height: 16, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
          ),
        ),
      ),
    ));
  }
}
