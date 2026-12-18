import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_l10n.dart';
import '../../services/matrix_widget_bridge.dart';
import '../../services/dtn_widget_bridge.dart';
import '../../settings/kaal_settings.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/add_back_button.dart';
import '../../widgets/kaal_toggle.dart';
import '../../widgets/kaal_top_bar.dart';
import '../../widgets/wallpaper_background.dart';

class WidgetPreviewScreen extends ConsumerStatefulWidget {
  const WidgetPreviewScreen({super.key});

  @override
  ConsumerState<WidgetPreviewScreen> createState() => _WidgetPreviewScreenState();
}

class _WidgetPreviewScreenState extends ConsumerState<WidgetPreviewScreen> {
  int _wgtTheme = 0; // 0=Glass, 1=Light, 2=Dark

  @override
  Widget build(BuildContext context) {
    final colors    = KaalTheme.of(context).colors;
    final safeBot   = MediaQuery.of(context).padding.bottom;
    final wallpaper = ref.watch(kaalSettingsProvider).wallpaper;

    return Stack(children: [
      Positioned.fill(child: WallpaperBackground(wallpaper: wallpaper)),
      Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KaalTopBar(
            title: context.tr('Choose widgets and sizes'),
            leading: AddBackButton(onTap: () => Navigator.of(context).pop()),
            actions: [
              Container(
                padding: const EdgeInsets.fromLTRB(8, 2, 8, 2),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF5856D6), KaalColors.acc],
                    begin: Alignment.topLeft, end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text('PRO',
                    style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                        fontWeight: FontWeight.w700, color: Colors.white, height: 1)),
              ),
            ],
          ),
          Expanded(
            child: _WCtx(
              wc: _WC.of(_wgtTheme),
              child: ListView(
                padding: EdgeInsets.fromLTRB(12, 8, 12, safeBot + 24),
                children: [
                  if (MatrixWidgetBridge.liveSupported) ...[
                    const _LiveMatrixRow(),
                    SizedBox(height: 8),
                  ],
                  _ProGateBanner(colors: colors),
                  SizedBox(height: 8),
                  if (Theme.of(context).platform == TargetPlatform.android)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                      child: Text(
                        'Android currently supports adding the Do This Task Now widget. Other widget designs are iPhone previews.',
                        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily,
                            fontSize: 11, color: colors.ink3, height: 1.4),
                      ),
                    ),
                  _PreviewNote(colors: colors),
                  SizedBox(height: 8),
                  _ThemeSelector(selected: _wgtTheme,
                      onSelect: (v) => setState(() => _wgtTheme = v),
                      colors: colors),
                  SizedBox(height: 12),
                  _WgtSection(label: 'Active Focus · Home + Lock', settingsKey: 'wgt_activeFocus', colors: colors,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _ActiveFocusHomeWidget(), SizedBox(width: 8), _ActiveFocusLockWidget(),
                  ]),
                ),
                SizedBox(height: 8),
                _WgtSection(label: 'Top Task · Small', settingsKey: 'wgt_topTask', colors: colors, child: _TopTaskSmall()),
                SizedBox(height: 8),
                _WgtSection(label: 'Habit Streak · Small', settingsKey: 'wgt_habitStreak', colors: colors, child: _HabitStreakSmall()),
                SizedBox(height: 8),
                _WgtSection(label: 'Focus Timer · Small', settingsKey: 'wgt_focusTimer', colors: colors, child: _FocusTimerSmall()),
                SizedBox(height: 8),
                _WgtSection(label: 'Today Tasks · Medium', settingsKey: 'wgt_todayTasks', colors: colors, child: _TodayTasksMedium()),
                SizedBox(height: 8),
                _WgtSection(label: 'Goals Progress · Medium', settingsKey: 'wgt_goalsProgress', colors: colors, child: _GoalsProgressMedium()),
                SizedBox(height: 8),
                _WgtSection(label: 'Quad Summary · Medium', settingsKey: 'wgt_quadSummary', colors: colors, child: _QuadSummaryMedium()),
                SizedBox(height: 8),
                _WgtSection(label: 'Daily Quote · Medium', settingsKey: 'wgt_dailyQuote', colors: colors, child: _DailyQuoteMedium()),
                SizedBox(height: 8),
                _WgtSection(label: 'Active Focus · Large', settingsKey: 'wgt_activeFocusLg', colors: colors, child: _ActiveFocusLarge()),
                SizedBox(height: 8),
                _WgtSection(label: 'Today Command · Large', settingsKey: 'wgt_todayCommand', colors: colors, child: _TodayCommandLarge()),
                SizedBox(height: 8),
                _WgtSection(label: 'Today Card · Large', settingsKey: 'wgt_todayCard', colors: colors, child: _TodayCardLarge()),
                SizedBox(height: 8),
                _WgtSection(label: 'Today Card · Lock Screen', settingsKey: 'wgt_todayCardLock', colors: colors, child: _TodayCardLock()),
                SizedBox(height: 8),
                _WgtSection(label: 'Do This Task Now · Large', settingsKey: 'wgt_doThisNow', colors: colors, child: _DoThisNowLarge()),
                SizedBox(height: 8),
                _WgtSection(label: 'Do This Task Now · Lock Screen', settingsKey: 'wgt_doThisNowLock', colors: colors, child: _DoThisNowLock()),
                SizedBox(height: 8),
                _WgtSection(label: 'Next Event · Small', settingsKey: 'wgt_nextEvent', colors: colors, child: _NextEventSmall()),
                SizedBox(height: 8),
                _WgtSection(label: "Today's Schedule · Medium", settingsKey: 'wgt_todaySchedule', colors: colors, child: _TodaysScheduleMedium()),
                SizedBox(height: 8),
                _WgtSection(label: 'Habit Check · Small', settingsKey: 'wgt_habitCheck', colors: colors, child: _HabitCheckSmall()),
                SizedBox(height: 8),
                _WgtSection(label: 'Habits Today · Medium', settingsKey: 'wgt_habitsToday', colors: colors, child: _HabitsTodayMedium()),
                SizedBox(height: 8),
                _WgtSection(label: 'Last Note · Small', settingsKey: 'wgt_lastNote', colors: colors, child: _LastNoteSmall()),
                SizedBox(height: 8),
                _WgtSection(label: 'Recent Notes · Medium', settingsKey: 'wgt_recentNotes', colors: colors, child: _RecentNotesMedium()),
                SizedBox(height: 8),
                _WgtSection(label: 'Inbox · Small', settingsKey: 'wgt_inboxSmall', colors: colors, child: _InboxSmall()),
                SizedBox(height: 8),
                _WgtSection(label: 'Inbox · Medium', settingsKey: 'wgt_inboxMed', colors: colors, child: _InboxMedium()),
                SizedBox(height: 8),
                _WgtSection(label: 'Checklist · Medium', settingsKey: 'wgt_checklist', colors: colors, child: _ChecklistMedium()),
                SizedBox(height: 8),
                _WgtSection(label: 'Lock Screen · Inline', settingsKey: 'wgt_lockInline', colors: colors, child: _LockScreenInline()),
              ],
            ),
          ),
        ),
        ]),
      ),
    ]);
  }
}

// ── Live Matrix (Lock Screen) ─────────────────────────────────────────────────

class _LiveMatrixRow extends StatefulWidget {
  const _LiveMatrixRow();

  @override
  State<_LiveMatrixRow> createState() => _LiveMatrixRowState();
}

class _LiveMatrixRowState extends State<_LiveMatrixRow> {
  bool _on = false;

  @override
  void initState() {
    super.initState();
    MatrixWidgetBridge.isLiveOn().then((v) {
      if (mounted) setState(() => _on = v);
    }).catchError((_) {});
  }

  Future<void> _set(bool on) async {
    try {
      final now = await MatrixWidgetBridge.setLive(on);
      if (mounted) setState(() => _on = now);
    } on PlatformException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message ?? ''), behavior: SnackBarBehavior.floating));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0x120A84FF),
        border: Border.all(color: const Color(0x330A84FF)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Live Matrix', style: TextStyle(fontFamily: t.fontFamily, fontSize: 14,
                fontWeight: FontWeight.w600, color: t.colors.ink)),
            SizedBox(height: 2),
            Text('All four quadrants on your Lock Screen',
                style: TextStyle(fontFamily: t.fontFamily, fontSize: 12, color: t.colors.ink3)),
          ]),
        ),
        KaalToggle(value: _on, onChanged: _set),
      ]),
    );
  }
}

// ── Section label ─────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String text;
  final KaalColors colors;
  const _SectionLabel(this.text, this.colors);

  @override
  Widget build(BuildContext context) {
    return Text(text.toUpperCase(),
        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
            fontWeight: FontWeight.w700, letterSpacing: 0.5,
            color: colors.ink3, height: 1));
  }
}

// ── Widget section with enable/disable toggle ─────────────────────────────────

class _WgtSection extends ConsumerWidget {
  final String label;
  final String settingsKey;
  final KaalColors colors;
  final Widget child;
  const _WgtSection({required this.label, required this.settingsKey,
      required this.colors, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(kaalSettingsProvider.select((s) => s.sw(settingsKey)));
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: colors.surf,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.bdr, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(label.toUpperCase(),
                  style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
                      fontWeight: FontWeight.w700, letterSpacing: 0.5,
                      color: colors.ink3, height: 1)),
              const Spacer(),
              KaalToggle(
                value: enabled,
                onChanged: (v) {
                  ref.read(kaalSettingsProvider.notifier).toggle(settingsKey, v);
                  if (!v) return;

                  final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
                  final isAndroid = Theme.of(context).platform == TargetPlatform.android;
                  if (isIOS || (isAndroid && settingsKey == 'wgt_doThisNow')) {
                    final sizes = settingsKey == 'wgt_doThisNow'
                        ? const ['Small', 'Medium', 'Large']
                        : _sizesFromLabel(label);
                    showModalBottomSheet<void>(
                      context: context,
                      backgroundColor: Colors.transparent,
                      isScrollControlled: true,
                      builder: (_) => WidgetAddToHomeSheet(
                        colors: colors,
                        sizes: sizes,
                        settingsKey: settingsKey,
                      ),
                    );
                  } else if (isAndroid) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('This widget is not available on Android yet.'),
                      behavior: SnackBarBehavior.floating,
                    ));
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (enabled) ...[
            child,
            const SizedBox(height: 10),
            _AddToHomeBtn(
              colors: colors,
              sizes: settingsKey == 'wgt_doThisNow'
                  ? const ['Small', 'Medium', 'Large']
                  : _sizesFromLabel(label),
              settingsKey: settingsKey,
            ),
          ] else
            _DisabledPlaceholder(colors: colors),
        ],
      ),
    );
  }
}

class _DisabledPlaceholder extends StatelessWidget {
  final KaalColors colors;
  const _DisabledPlaceholder({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      decoration: BoxDecoration(
        border: Border.all(color: colors.bdr),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Center(
        child: Text('Widget disabled',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily,
                fontSize: 12, color: colors.ink3)),
      ),
    );
  }
}

// ── Pro gate banner ───────────────────────────────────────────────────────────

class _ProGateBanner extends StatelessWidget {
  final KaalColors colors;
  const _ProGateBanner({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(0, 0, 0, 0),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0x1F5856D6), Color(0x140A84FF)],
          begin: Alignment.topLeft, end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(width: 0.5, color: const Color(0x4D5856D6)),
      ),
      child: Row(children: [
        Text('📱', style: TextStyle(fontSize: 18)),
        SizedBox(width: 9),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(AppL10n.of(context).homeWidgetsPro,
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                    fontWeight: FontWeight.w700, color: KaalColors.acc2, height: 1.2)),
            Text(AppL10n.of(context).upgradeForWidgets,
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                    color: colors.ink3, height: 1.3)),
          ]),
        ),
        SizedBox(width: 9),
        Container(
          padding: const EdgeInsets.fromLTRB(10, 5, 10, 5),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF5856D6), KaalColors.acc],
              begin: Alignment.topLeft, end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(AppL10n.of(context).upgrade,
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  fontWeight: FontWeight.w700, color: Colors.white, height: 1)),
        ),
      ]),
    );
  }
}

class _PreviewNote extends StatelessWidget {
  final KaalColors colors;
  const _PreviewNote({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
      decoration: BoxDecoration(
        color: colors.surf2,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text('Preview only. Add TaskEra widgets to iOS home screen after upgrading.',
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
              color: colors.ink3, height: 1.4)),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// Widget mockups (dark-themed — represent the actual OS widgets)
// ══════════════════════════════════════════════════════════════════════════════

// ── Active Focus · Home ───────────────────────────────────────────────────────

class _ActiveFocusHomeWidget extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return _WF(
      width: 170, height: 130,
      gradient: const [Color(0xFF071426), Color(0xFF101923)],
      gradBorder: const Color(0x590A84FF),
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.access_time_rounded, color: Color(0xFF0A84FF), size: 13),
          SizedBox(width: 5),
          Text('TASKERA LIVE',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                  fontWeight: FontWeight.w700, color: plainText ? Colors.white : Color(0xFF409CFF), height: 1)),
          const Spacer(),
          Container(
            padding: const EdgeInsets.fromLTRB(5, 1, 5, 1),
            decoration: BoxDecoration(
              color: const Color(0x21127000),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text('HABIT',
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                    fontWeight: FontWeight.w700, color: plainText ? Colors.white : Color(0xFF9FCD44), height: 1)),
          ),
        ]),
        SizedBox(height: 7),
        Text('Gym workout',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                fontWeight: FontWeight.w700, color: wc.text, height: 1.25)),
        SizedBox(height: 2),
        Text('Habit · In progress',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                color: wc.sub, height: 1.25)),
        const Spacer(),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: const LinearProgressIndicator(
            value: 0.32,
            minHeight: 4,
            backgroundColor: Color(0x1FFFFFFF),
            valueColor: AlwaysStoppedAnimation(Color(0xFF0A84FF)),
          ),
        ),
        SizedBox(height: 4),
        Text('35:00',
            style: TextStyle(fontFamily: KaalTheme.of(context).type.numberFontFamily, fontSize: 13,
                fontVariations: [FontVariation('wght', 700)],
                color: wc.text, height: 1)),
      ]),
    );
  }
}

class _ActiveFocusLockWidget extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
        decoration: BoxDecoration(
          color: const Color(0x14FFFFFF),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(width: 0.5, color: const Color(0x24FFFFFF)),
        ),
        child: Row(children: [
          Container(
            width: 24, height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(width: 2, color: const Color(0x590A84FF)),
            ),
            child: Center(
              child: SizedBox(width: 7, height: 7,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: Color(0xFF0A84FF), shape: BoxShape.circle),
                  )),
            ),
          ),
          SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Gym workout',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                      fontWeight: FontWeight.w700, color: Colors.white, height: 1.2)),
              Text('35:00 · In progress',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                      color: Color(0x80FFFFFF), height: 1.3)),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ── Small widgets ─────────────────────────────────────────────────────────────

class _TopTaskSmall extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final wc = _WCtx.of(context);
    return _WF(
      width: 130, height: 130,
      gradient: const [Color(0xFF0A0A0C), Color(0xFF1E1E22)],
      gradBorder: const Color(0x40FFFFFF),
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 8, height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(width: 1.5, color: KaalColors.acc),
            ),
            child: Center(child: Container(width: 3, height: 3,
                decoration: const BoxDecoration(
                  color: Color(0xFF3D8BFF), shape: BoxShape.circle))),
          ),
          SizedBox(width: 5),
          Text('TaskEra',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                  fontWeight: FontWeight.w600, color: wc.text, height: 1)),
        ]),
        SizedBox(height: 4),
        Text('Top task today',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
                color: wc.sub, height: 1.3)),
        SizedBox(height: 4),
        Expanded(
          child: Text('Assignment submission',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                  fontWeight: FontWeight.w500, color: wc.text, height: 1.3)),
        ),
        Row(children: [
          Container(width: 5, height: 5,
              decoration: const BoxDecoration(color: KaalColors.q1, shape: BoxShape.circle)),
          SizedBox(width: 4),
          Text('Q1 · Score 9.2',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  color: wc.sub, height: 1)),
        ]),
      ]),
    );
  }
}

class _HabitStreakSmall extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return _WF(
      width: 130, height: 130,
      gradient: const [Color(0xFF120A1F), Color(0xFF1A0D2E)],
      gradBorder: const Color(0x4DBF5AF2),
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 8, height: 8,
              decoration: const BoxDecoration(color: Color(0xFFBF5AF2), shape: BoxShape.circle)),
          SizedBox(width: 4),
          Text('Habits',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  fontWeight: FontWeight.w600, color: plainText ? Colors.white : Color(0xFFBF5AF2), height: 1)),
        ]),
        SizedBox(height: 6),
        Text('14🔥',
            style: TextStyle(fontFamily: KaalTheme.of(context).type.numberFontFamily, fontSize: 24,
                fontVariations: [FontVariation('wght', 700)],
                color: wc.text, height: 1)),
        Text('streak · 3/4 today',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                color: wc.sub, height: 1.3)),
        const Spacer(),
        Row(children: [
          Expanded(child: Container(height: 4,
              decoration: BoxDecoration(color: const Color(0xFFBF5AF2),
                  borderRadius: BorderRadius.circular(2)))),
          SizedBox(width: 2),
          Expanded(child: Container(height: 4,
              decoration: BoxDecoration(color: const Color(0xFFBF5AF2),
                  borderRadius: BorderRadius.circular(2)))),
          SizedBox(width: 2),
          Expanded(child: Container(height: 4,
              decoration: BoxDecoration(color: const Color(0xFFBF5AF2),
                  borderRadius: BorderRadius.circular(2)))),
          SizedBox(width: 2),
          Expanded(child: Container(height: 4,
              decoration: BoxDecoration(color: const Color(0x26FFFFFF),
                  borderRadius: BorderRadius.circular(2)))),
        ]),
      ]),
    );
  }
}

class _FocusTimerSmall extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final wc = _WCtx.of(context);
    return _WF(
      width: 130, height: 130,
      gradient: const [Color(0xFF0A1628), Color(0xFF0D1E3A)],
      gradBorder: const Color(0x4D0A84FF),
      wc: wc,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 60, height: 60,
            child: CustomPaint(
              painter: _CircularTimerPainter(progress: 0.75),
              child: Center(
                child: Text('23:41',
                    style: TextStyle(fontFamily: KaalTheme.of(context).type.numberFontFamily, fontSize: 12,
                        fontVariations: [FontVariation('wght', 700)],
                        color: wc.text, height: 1)),
              ),
            ),
          ),
          SizedBox(height: 4),
          Text('Chapter 4 study',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  color: wc.sub, height: 1.3)),
        ],
      ),
    );
  }
}

class _CircularTimerPainter extends CustomPainter {
  final double progress;
  const _CircularTimerPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2, cy = size.height / 2, r = size.width / 2 - 3;
    final bg = Paint()
      ..color = const Color(0x330A84FF)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke;
    final fg = Paint()
      ..color = const Color(0xFF0A84FF)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(Offset(cx, cy), r, bg);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r),
      -3.14159 / 2,
      2 * 3.14159 * progress,
      false,
      fg,
    );
  }

  @override
  bool shouldRepaint(_CircularTimerPainter old) => old.progress != progress;
}

// ── Medium widgets ────────────────────────────────────────────────────────────

class _TodayTasksMedium extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final wc = _WCtx.of(context);
    return _WF(
      gradient: const [Color(0xFF0A0A0C), Color(0xFF1E1E22)],
      gradBorder: const Color(0x40FFFFFF),
      wc: wc,
      child: Column(children: [
        Row(children: [
          Text('Today · 6 tasks',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                  fontWeight: FontWeight.w600, color: wc.text, height: 1)),
          const Spacer(),
          Text('Tue 29',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                  color: wc.sub, height: 1)),
        ]),
        SizedBox(height: 8),
        _TaskLine(dot: KaalColors.q1, text: 'Assignment submission', badge: 'P1',
            badgeBg: const Color(0x24FF453A), badgeFg: const Color(0xFFFF8080)),
        SizedBox(height: 4),
        _TaskLine(dot: KaalColors.q2, text: 'Study for exam — Chapter 4', badge: 'P2',
            badgeBg: const Color(0x24FF9500), badgeFg: const Color(0xFFFF9500)),
        SizedBox(height: 4),
        Opacity(
          opacity: 0.6,
          child: _TaskLine(dot: KaalColors.q2, text: 'Morning journaling', badge: 'P3',
              badgeBg: Colors.transparent, badgeFg: const Color(0x59FFFFFF)),
        ),
      ]),
    );
  }
}

class _TaskLine extends StatelessWidget {
  final Color dot;
  final String text;
  final String badge;
  final Color badgeBg;
  final Color badgeFg;
  const _TaskLine({required this.dot, required this.text, required this.badge,
      required this.badgeBg, required this.badgeFg});

  @override
  Widget build(BuildContext context) {
    final wc = _WCtx.of(context);
    return Row(children: [
      Container(width: 10, height: 10,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(width: 1.5, color: dot),
        ),
      ),
      SizedBox(width: 6),
      Expanded(
        child: Text(text,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                color: wc.text, height: 1.2)),
      ),
      SizedBox(width: 4),
      Container(
        padding: const EdgeInsets.fromLTRB(4, 1, 4, 1),
        decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(3)),
        child: Text(badge,
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                color: wc.isGlass ? badgeFg : wc.sub, height: 1)),
      ),
    ]);
  }
}

class _GoalsProgressMedium extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return _WF(
      gradient: const [Color(0xFF0D1A0D), Color(0xFF0A1E14)],
      gradBorder: const Color(0x407FBA00),
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 8, height: 8,
              decoration: const BoxDecoration(color: KaalColors.q2, shape: BoxShape.circle)),
          SizedBox(width: 5),
          Text('Goals · April',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: wc.isGlass ? (plainText ? Colors.white : const Color(0xFF9FCD44)) : const Color(0xFF9FCD44),
                  height: 1)),
        ]),
        SizedBox(height: 10),
        _GoalBar(label: 'Launch MVP', percent: 0.60,
            pctColor: const Color(0xFF9FCD44), barColor: KaalColors.q2),
        SizedBox(height: 7),
        _GoalBar(label: 'Exercise habit', percent: 0.43,
            pctColor: const Color(0xFFBF5AF2), barColor: const Color(0xFFBF5AF2)),
        SizedBox(height: 7),
        _GoalBar(label: 'Read 12 books', percent: 0.25,
            pctColor: const Color(0xFF409CFF), barColor: const Color(0xFF409CFF)),
      ]),
    );
  }
}

class _GoalBar extends StatelessWidget {
  final String label;
  final double percent;
  final Color pctColor;
  final Color barColor;
  const _GoalBar({required this.label, required this.percent,
      required this.pctColor, required this.barColor});

  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return Column(children: [
      Row(children: [
        Expanded(child: Text(label,
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                color: wc.text, height: 1.2))),
        Text('${(percent * 100).round()}%',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                fontWeight: FontWeight.w700,
                color: wc.isGlass ? (plainText ? Colors.white : pctColor) : pctColor,
                height: 1)),
      ]),
      SizedBox(height: 3),
      ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: LinearProgressIndicator(
          value: percent,
          minHeight: 4,
          backgroundColor: const Color(0x1AFFFFFF),
          valueColor: AlwaysStoppedAnimation(barColor),
        ),
      ),
    ]);
  }
}

class _QuadSummaryMedium extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final wc = _WCtx.of(context);
    return _WF(
      gradient: const [Color(0xFF0A0A0C), Color(0xFF1E1E22)],
      gradBorder: const Color(0x40FFFFFF),
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text("Today's quads",
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                  fontWeight: FontWeight.w600, color: wc.text, height: 1)),
          const Spacer(),
          Text('Tue 29',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  color: wc.sub, height: 1)),
        ]),
        SizedBox(height: 8),
        Row(children: [
          Expanded(child: _QuadMiniCell(label: 'Q1 Do Now', count: '2',
              bg: const Color(0x26F25022), border: const Color(0x4DF25022),
              labelColor: KaalColors.q1)),
          SizedBox(width: 4),
          Expanded(child: _QuadMiniCell(label: 'Q2 Schedule', count: '6',
              bg: const Color(0x1F7FBA00), border: const Color(0x407FBA00),
              labelColor: KaalColors.q2)),
        ]),
        SizedBox(height: 4),
        Row(children: [
          Expanded(child: _QuadMiniCell(label: 'Q3 Delegate', count: '4',
              bg: const Color(0x1A00A4EF), border: const Color(0x3300A4EF),
              labelColor: KaalColors.q3)),
          SizedBox(width: 4),
          Expanded(child: _QuadMiniCell(label: 'Q4 Eliminate', count: '2',
              bg: const Color(0x1AFFB900), border: const Color(0x33FFB900),
              labelColor: KaalColors.q4)),
        ]),
      ]),
    );
  }
}

class _QuadMiniCell extends StatelessWidget {
  final String label;
  final String count;
  final Color bg;
  final Color border;
  final Color labelColor;
  const _QuadMiniCell({required this.label, required this.count,
      required this.bg, required this.border, required this.labelColor});

  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(width: 0.5, color: border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label.toUpperCase(),
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 8,
                fontWeight: FontWeight.w700,
                color: wc.isGlass ? (plainText ? Colors.white : labelColor) : wc.sub,
                letterSpacing: 0.3, height: 1)),
        Text(count,
            style: TextStyle(fontFamily: KaalTheme.of(context).type.numberFontFamily, fontSize: 18,
                fontVariations: [FontVariation('wght', 600)],
                color: wc.text, height: 1.1)),
      ]),
    );
  }
}

class _DailyQuoteMedium extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final wc = _WCtx.of(context);
    return _WF(
      padding: const EdgeInsets.all(14),
      gradient: const [Color(0xFF0D0D1A), Color(0xFF1A0D2E)],
      gradBorder: const Color(0x33BF5AF2),
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('"',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 20,
                color: const Color(0x99BF5AF2), height: 1)),
        SizedBox(height: 6),
        Text(
          'What is important is seldom urgent and what is urgent is seldom important.',
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
              fontStyle: FontStyle.italic,
              color: wc.text, height: 1.55),
        ),
        SizedBox(height: 8),
        Text('— Dwight D. Eisenhower',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                color: wc.sub, height: 1)),
      ]),
    );
  }
}

// ── Large widgets ─────────────────────────────────────────────────────────────

class _ActiveFocusLarge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return _WF(
      height: 245,
      padding: const EdgeInsets.all(16),
      gradient: const [Color(0xFF061120), Color(0xFF101923)],
      gradBorder: const Color(0x520A84FF),
      radius: 22,
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.access_time_rounded, color: Color(0xFF0A84FF), size: 17),
          SizedBox(width: 7),
          Text('TASKERA LIVE',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  fontWeight: FontWeight.w800, letterSpacing: 0.6,
                  color: wc.isGlass ? (plainText ? Colors.white : const Color(0xFF409CFF)) : const Color(0xFF409CFF),
                  height: 1)),
          const Spacer(),
          Container(
            padding: const EdgeInsets.fromLTRB(7, 3, 7, 3),
            decoration: BoxDecoration(
              color: const Color(0x24127000),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text('HABIT',
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: wc.isGlass ? (plainText ? Colors.white : const Color(0xFF9FCD44)) : const Color(0xFF9FCD44),
                    height: 1)),
          ),
        ]),
        SizedBox(height: 12),
        Expanded(
          child: Row(children: [
            SizedBox(
              width: 112, height: 112,
              child: CustomPaint(
                painter: _CircularTimerPainter(progress: 0.32),
                child: Center(
                  child: Text('35:00',
                      style: TextStyle(fontFamily: KaalTheme.of(context).type.numberFontFamily, fontSize: 20,
                          fontVariations: [FontVariation('wght', 700)],
                          color: wc.text, height: 1)),
                ),
              ),
            ),
            SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Gym workout',
                    style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 22,
                        fontWeight: FontWeight.w700, color: wc.text, height: 1.16)),
                SizedBox(height: 6),
                Text('Habit · In progress',
                    style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                        color: wc.sub, height: 1.35)),
                SizedBox(height: 12),
                Row(children: [
                  Expanded(child: Container(height: 5,
                      decoration: BoxDecoration(color: const Color(0xFF0A84FF),
                          borderRadius: BorderRadius.circular(3)))),
                  SizedBox(width: 6),
                  Expanded(child: Container(height: 5,
                      decoration: BoxDecoration(color: const Color(0xFF0A84FF),
                          borderRadius: BorderRadius.circular(3)))),
                  SizedBox(width: 6),
                  Expanded(child: Container(height: 5,
                      decoration: BoxDecoration(color: const Color(0x24FFFFFF),
                          borderRadius: BorderRadius.circular(3)))),
                  SizedBox(width: 6),
                  Expanded(child: Container(height: 5,
                      decoration: BoxDecoration(color: const Color(0x24FFFFFF),
                          borderRadius: BorderRadius.circular(3)))),
                ]),
              ]),
            ),
          ]),
        ),
        SizedBox(height: 8),
        Text('Shows the running habit/task outside the app.',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                color: wc.sub, height: 1.3)),
      ]),
    );
  }
}

class _TodayCommandLarge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return _WF(
      height: 245,
      padding: const EdgeInsets.all(16),
      gradient: const [Color(0xFF0A0A0C), Color(0xFF18181D)],
      gradBorder: const Color(0x40FFFFFF),
      radius: 22,
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('Today · 11 tasks',
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                    fontWeight: FontWeight.w800, color: wc.text, height: 1)),
          ),
          Text('25% done',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: wc.isGlass ? (plainText ? Colors.white : const Color(0xFF9FCD44)) : const Color(0xFF9FCD44),
                  height: 1)),
        ]),
        SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: const LinearProgressIndicator(
            value: 0.25, minHeight: 5,
            backgroundColor: Color(0x1AFFFFFF),
            valueColor: AlwaysStoppedAnimation(Color(0xFF9FCD44)),
          ),
        ),
        SizedBox(height: 12),
        Row(children: [
          Expanded(child: _CommandQuadCell(
            label: 'Q1 DO NOW', count: '2', sub: '1 overdue',
            bg: const Color(0x29F25022), border: const Color(0x59F25022),
            color: KaalColors.q1,
          )),
          SizedBox(width: 7),
          Expanded(child: _CommandQuadCell(
            label: 'Q2 FOCUS', count: '6', sub: '3 scheduled',
            bg: const Color(0x247FBA00), border: const Color(0x4D7FBA00),
            color: const Color(0xFF9FCD44),
          )),
        ]),
        SizedBox(height: 12),
        _LargeLine(dot: KaalColors.q1, text: 'Submit assignment before deadline'),
        SizedBox(height: 6),
        Opacity(opacity: 0.72,
            child: _LargeLine(dot: KaalColors.q2, text: 'Study for exam - Chapter 4')),
      ]),
    );
  }
}

class _CommandQuadCell extends StatelessWidget {
  final String label, count, sub;
  final Color bg, border, color;
  const _CommandQuadCell({required this.label, required this.count, required this.sub,
      required this.bg, required this.border, required this.color});

  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(width: 0.5, color: border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                fontWeight: FontWeight.w800,
                color: wc.isGlass ? (plainText ? Colors.white : color) : color,
                height: 1)),
        Text(count,
            style: TextStyle(fontFamily: KaalTheme.of(context).type.numberFontFamily, fontSize: 28,
                fontVariations: [FontVariation('wght', 700)],
                color: wc.text, height: 1.1)),
        Text(sub,
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                color: wc.sub, height: 1)),
      ]),
    );
  }
}

class _LargeLine extends StatelessWidget {
  final Color dot;
  final String text;
  const _LargeLine({required this.dot, required this.text});

  @override
  Widget build(BuildContext context) {
    final wc = _WCtx.of(context);
    return Row(children: [
      Container(width: 9, height: 9,
        decoration: BoxDecoration(shape: BoxShape.circle,
            border: Border.all(width: 1.5, color: dot)),
      ),
      SizedBox(width: 7),
      Expanded(child: Text(text,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
              color: wc.text, height: 1.2))),
    ]);
  }
}

class _TodayCardLarge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return _WF(
      height: 245,
      padding: const EdgeInsets.all(16),
      gradient: const [Color(0xFF0A0A0C), Color(0xFF18181D)],
      gradBorder: const Color(0x40FFFFFF),
      radius: 22,
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Today',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                  fontWeight: FontWeight.w800, color: wc.text,
                  letterSpacing: -0.2, height: 1)),
          const Spacer(),
          Text('Wed 13',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  color: wc.sub, height: 1)),
        ]),
        SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: const LinearProgressIndicator(
            value: 0.25, minHeight: 4,
            backgroundColor: Color(0x14FFFFFF),
            valueColor: AlwaysStoppedAnimation(Color(0xFF9FCD44)),
          ),
        ),
        SizedBox(height: 6),
        Row(children: [
          Text('3 of 11 done',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  color: wc.sub, height: 1)),
          const Spacer(),
          Text('25%',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: wc.isGlass ? (plainText ? Colors.white : const Color(0xFF9FCD44)) : const Color(0xFF9FCD44),
                  height: 1)),
        ]),
        SizedBox(height: 10),
        _TodayCardLine(dot: KaalColors.q1, text: 'Submit assignment before deadline',
            badge: 'Q1', badgeBg: const Color(0x24FF453A), badgeFg: const Color(0xFFFF8080)),
        SizedBox(height: 6),
        Opacity(opacity: 0.75, child: _TodayCardLine(dot: KaalColors.q2,
            text: 'Study for exam — Chapter 4',
            badge: 'Q2', badgeBg: const Color(0x247FBA00), badgeFg: const Color(0xFF9FCD44))),
        SizedBox(height: 6),
        Opacity(opacity: 0.45, child: _TodayCardLine(
            dot: const Color(0x33FFFFFF),
            text: 'Reply to Priya re: launch',
            badge: 'Q3', badgeBg: Colors.transparent, badgeFg: const Color(0x4DFFFFFF))),
        const Spacer(),
        Text('+8 more · TaskEra',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                color: wc.sub, height: 1)),
      ]),
    );
  }
}

class _TodayCardLine extends StatelessWidget {
  final Color dot;
  final String text, badge;
  final Color badgeBg, badgeFg;
  const _TodayCardLine({required this.dot, required this.text,
      required this.badge, required this.badgeBg, required this.badgeFg});

  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return Row(children: [
      Container(width: 9, height: 9,
          decoration: BoxDecoration(shape: BoxShape.circle,
              border: Border.all(width: 1.5, color: dot))),
      SizedBox(width: 7),
      Expanded(child: Text(text, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
              color: wc.text, height: 1.2))),
      SizedBox(width: 4),
      Container(
        padding: const EdgeInsets.fromLTRB(5, 1, 5, 1),
        decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(3)),
        child: Text(badge, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
            color: wc.isGlass ? (plainText ? Colors.white : badgeFg) : wc.sub, height: 1)),
      ),
    ]);
  }
}

class _TodayCardLock extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 10, 13, 10),
      decoration: BoxDecoration(
        color: const Color(0x12FFFFFF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(width: 0.5, color: const Color(0x1FFFFFFF)),
      ),
      child: Row(children: [
        Container(
          width: 26, height: 26,
          decoration: BoxDecoration(
            color: const Color(0x267FBA00),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(width: 0.5, color: const Color(0x4D7FBA00)),
          ),
          child: Icon(Icons.check_box_rounded, color: Color(0xFF9FCD44), size: 14),
        ),
        SizedBox(width: 9),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Today · 3 of 11 done',
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                    fontWeight: FontWeight.w700, color: Colors.white, height: 1.2)),
            Text('Next: Submit assignment · Q1 · TaskEra',
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                    color: Color(0x73FFFFFF), height: 1.3)),
          ]),
        ),
        Text('25%',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                fontWeight: FontWeight.w700, color: plainText ? Colors.white : Color(0xFF9FCD44), height: 1)),
      ]),
    );
  }
}

class _DoThisNowLarge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return _WF(
      height: 245,
      padding: const EdgeInsets.all(16),
      gradient: const [Color(0xFF120808), Color(0xFF1E1008)],
      gradBorder: const Color(0x4DF25022),
      radius: 22,
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.play_arrow_rounded, color: KaalColors.q1, size: 13),
          SizedBox(width: 6),
          Text('DO THIS TASK NOW',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  fontWeight: FontWeight.w800, letterSpacing: 0.6,
                  color: wc.isGlass ? (plainText ? Colors.white : KaalColors.q1) : KaalColors.q1,
                  height: 1)),
          const Spacer(),
          Container(
            padding: const EdgeInsets.fromLTRB(7, 2, 7, 2),
            decoration: BoxDecoration(
              color: const Color(0x24F25022),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text('Q1 · URGENT',
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: wc.isGlass ? (plainText ? Colors.white : KaalColors.q1) : KaalColors.q1,
                    height: 1)),
          ),
        ]),
        const Spacer(),
        Text('Submit assignment before deadline',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 21,
                fontWeight: FontWeight.w700, color: wc.text, height: 1.2)),
        SizedBox(height: 8),
        Row(children: [
          Container(width: 7, height: 7,
              decoration: const BoxDecoration(
                  color: Color(0xFFFF453A), shape: BoxShape.circle)),
          SizedBox(width: 6),
          Text('Overdue · AI Score 9.2',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                  color: wc.sub, height: 1)),
        ]),
        SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: const LinearProgressIndicator(
            value: 0, minHeight: 4,
            backgroundColor: Color(0x1AFFFFFF),
            valueColor: AlwaysStoppedAnimation(KaalColors.q1),
          ),
        ),
        SizedBox(height: 8),
        Row(children: [
          Text('Tap to start · Skip →',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  color: wc.sub, height: 1)),
          const Spacer(),
          Text('TaskEra',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  fontWeight: FontWeight.w700, color: wc.sub, height: 1)),
        ]),
      ]),
    );
  }
}

class _DoThisNowLock extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 10, 13, 10),
      decoration: BoxDecoration(
        color: const Color(0x14F25022),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(width: 0.5, color: const Color(0x40F25022)),
      ),
      child: Row(children: [
        Container(
          width: 26, height: 26,
          decoration: const BoxDecoration(
            color: Color(0x2EF25022), shape: BoxShape.circle,
            border: Border.fromBorderSide(BorderSide(
                color: Color(0x66F25022), width: 0.5)),
          ),
          child: Icon(Icons.play_arrow_rounded, color: KaalColors.q1, size: 12),
        ),
        SizedBox(width: 9),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Submit assignment before deadline',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                    fontWeight: FontWeight.w700, color: Colors.white, height: 1.2)),
            Text('Q1 · Urgent · Score 9.2 · TaskEra',
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                    color: Color(0x73FFFFFF), height: 1.3)),
          ]),
        ),
      ]),
    );
  }
}

class _NextEventSmall extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return _WF(
      width: 130, height: 130,
      gradient: const [Color(0xFF0A1628), Color(0xFF0D1E3A)],
      gradBorder: const Color(0x4D00A4EF),
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 7, height: 7,
              decoration: const BoxDecoration(color: KaalColors.q3, shape: BoxShape.circle)),
          SizedBox(width: 4),
          Text('Calendar',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: wc.isGlass ? (plainText ? Colors.white : KaalColors.q3) : KaalColors.q3,
                  height: 1)),
        ]),
        const Spacer(),
        Text('Next · 11:00 AM',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                color: wc.sub, height: 1.3)),
        SizedBox(height: 3),
        Text('Q2 planning review',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                fontWeight: FontWeight.w600, color: wc.text, height: 1.3)),
        SizedBox(height: 4),
        Text('30 min · 6 people',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                color: wc.sub, height: 1)),
      ]),
    );
  }
}

class _TodaysScheduleMedium extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final wc = _WCtx.of(context);
    return _WF(
      gradient: const [Color(0xFF0A1628), Color(0xFF0D1E3A)],
      gradBorder: const Color(0x4000A4EF),
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Today · 3 events',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                  fontWeight: FontWeight.w600, color: wc.text, height: 1))),
          Text('Tue 29',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  color: wc.sub, height: 1)),
        ]),
        SizedBox(height: 8),
        _ScheduleLine(time: '9 AM', label: 'Team standup',
            bg: const Color(0x2600A4EF), border: const Color(0x4D00A4EF),
            labelColor: KaalColors.q3),
        SizedBox(height: 5),
        _ScheduleLine(time: '11 AM', label: 'Q2 planning review · Invite',
            bg: const Color(0x1A7FBA00), border: const Color(0x407FBA00),
            labelColor: const Color(0xFF9FCD44)),
        SizedBox(height: 5),
        _ScheduleLine(time: '2 PM', label: 'Design sync',
            bg: const Color(0x0FFFFFFF), border: Colors.transparent,
            labelColor: const Color(0x99FFFFFF)),
      ]),
    );
  }
}

class _ScheduleLine extends StatelessWidget {
  final String time, label;
  final Color bg, border, labelColor;
  const _ScheduleLine({required this.time, required this.label,
      required this.bg, required this.border, required this.labelColor});

  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return Row(children: [
      SizedBox(
        width: 36,
        child: Text(time,
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                color: wc.sub, height: 1)),
      ),
      Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
            border: border == Colors.transparent ? null
                : Border.all(width: 0.5, color: border),
          ),
          child: Text(label, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: wc.isGlass ? (plainText ? Colors.white : labelColor) : labelColor,
                  height: 1.2)),
        ),
      ),
    ]);
  }
}

class _HabitCheckSmall extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return _WF(
      width: 130, height: 130,
      gradient: const [Color(0xFF120A1F), Color(0xFF1A0D2E)],
      gradBorder: const Color(0x4DBF5AF2),
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 7, height: 7,
              decoration: const BoxDecoration(color: Color(0xFFBF5AF2), shape: BoxShape.circle)),
          SizedBox(width: 4),
          Text('Habits',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: wc.isGlass ? (plainText ? Colors.white : const Color(0xFFBF5AF2)) : const Color(0xFFBF5AF2),
                  height: 1)),
        ]),
        SizedBox(height: 4),
        Text('Today · 1 of 4 done',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                color: wc.sub, height: 1)),
        const Spacer(),
        _HabitCheckLine(done: true, label: 'Morning journal'),
        SizedBox(height: 4),
        _HabitCheckLine(done: false, label: 'Gym workout'),
        SizedBox(height: 4),
        _HabitCheckLine(done: false, label: 'Read 30 min'),
      ]),
    );
  }
}

class _HabitCheckLine extends StatelessWidget {
  final bool done;
  final String label;
  const _HabitCheckLine({required this.done, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(
        width: 10, height: 10,
        decoration: BoxDecoration(
          color: done ? const Color(0xFFBF5AF2) : Colors.transparent,
          shape: BoxShape.circle,
          border: done ? null : Border.all(width: 1.5, color: const Color(0x33FFFFFF)),
        ),
        child: done ? Icon(Icons.check, color: Colors.white, size: 7) : null,
      ),
      SizedBox(width: 5),
      Text(label,
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
              color: done ? const Color(0xB3FFFFFF) : const Color(0x59FFFFFF),
              height: 1)),
    ]);
  }
}

class _HabitsTodayMedium extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return _WF(
      gradient: const [Color(0xFF120A1F), Color(0xFF1A0D2E)],
      gradBorder: const Color(0x33BF5AF2),
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Habits · 1 of 4',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                  fontWeight: FontWeight.w600, color: wc.text, height: 1))),
          Text('14🔥',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: wc.isGlass ? (plainText ? Colors.white : const Color(0xFFBF5AF2)) : const Color(0xFFBF5AF2),
                  height: 1)),
        ]),
        SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: const LinearProgressIndicator(
            value: 0.25, minHeight: 3,
            backgroundColor: Color(0x1AFFFFFF),
            valueColor: AlwaysStoppedAnimation(Color(0xFFBF5AF2)),
          ),
        ),
        SizedBox(height: 8),
        _HabitMediumLine(done: true, label: 'Morning journaling'),
        SizedBox(height: 5),
        _HabitMediumLine(done: false, label: 'Gym workout'),
        SizedBox(height: 5),
        _HabitMediumLine(done: false, label: 'Read 30 min'),
        SizedBox(height: 5),
        _HabitMediumLine(done: false, label: 'Cold shower'),
      ]),
    );
  }
}

class _HabitMediumLine extends StatelessWidget {
  final bool done;
  final String label;
  const _HabitMediumLine({required this.done, required this.label});

  @override
  Widget build(BuildContext context) {
    final wc = _WCtx.of(context);
    return Row(children: [
      Container(
        width: 11, height: 11,
        decoration: BoxDecoration(
          color: done ? const Color(0xFFBF5AF2) : Colors.transparent,
          shape: BoxShape.circle,
          border: done ? null : Border.all(width: 1.5, color: const Color(0x33FFFFFF)),
        ),
        child: done ? Icon(Icons.check, color: Colors.white, size: 8) : null,
      ),
      SizedBox(width: 7),
      Text(label,
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
              color: done ? wc.text : wc.sub, height: 1.2)),
    ]);
  }
}

class _LastNoteSmall extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return _WF(
      width: 130, height: 130,
      gradient: const [Color(0xFF1A1400), Color(0xFF2A1F00)],
      gradBorder: const Color(0x40FFB900),
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 7, height: 7,
              decoration: const BoxDecoration(color: KaalColors.q4, shape: BoxShape.circle)),
          SizedBox(width: 4),
          Text('Notes',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: wc.isGlass ? (plainText ? Colors.white : KaalColors.q4) : KaalColors.q4,
                  height: 1)),
        ]),
        SizedBox(height: 8),
        Expanded(
          child: Text('MVP launch plan v2',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13,
                  fontWeight: FontWeight.w600, color: wc.text, height: 1.3)),
        ),
        Text('Updated today',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                color: wc.sub, height: 1)),
      ]),
    );
  }
}

class _RecentNotesMedium extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return _WF(
      gradient: const [Color(0xFF1A1400), Color(0xFF2A1F00)],
      gradBorder: const Color(0x33FFB900),
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Notes · 3 recent',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                  fontWeight: FontWeight.w600, color: wc.text, height: 1))),
          Text('TaskEra',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  color: wc.isGlass ? (plainText ? Colors.white : const Color(0x99FFB900)) : KaalColors.q4,
                  height: 1)),
        ]),
        SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(9, 6, 9, 6),
          decoration: BoxDecoration(
            color: const Color(0x14FFB900),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(width: 0.5, color: const Color(0x26FFB900)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('MVP launch plan v2',
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                    fontWeight: FontWeight.w500, color: wc.text, height: 1.2)),
            Text('Updated today',
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                    color: wc.sub, height: 1.3)),
          ]),
        ),
        SizedBox(height: 5),
        _NoteRow(title: 'Q2 goals review', time: 'Yesterday'),
        SizedBox(height: 5),
        _NoteRow(title: 'Investor meeting notes', time: '2d ago'),
      ]),
    );
  }
}

class _NoteRow extends StatelessWidget {
  final String title, time;
  const _NoteRow({required this.title, required this.time});

  @override
  Widget build(BuildContext context) {
    final wc = _WCtx.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 6, 9, 6),
      decoration: BoxDecoration(
        color: const Color(0x0AFFFFFF),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                color: wc.text, height: 1.2)),
        Text(time,
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                color: wc.sub, height: 1.3)),
      ]),
    );
  }
}

class _InboxSmall extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return _WF(
      width: 130, height: 130,
      gradient: const [Color(0xFF0D0F1A), Color(0xFF141626)],
      gradBorder: const Color(0x400A84FF),
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 7, height: 7,
              decoration: const BoxDecoration(color: KaalColors.acc, shape: BoxShape.circle)),
          SizedBox(width: 4),
          Text('Inbox',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: wc.isGlass ? (plainText ? Colors.white : KaalColors.acc) : KaalColors.acc,
                  height: 1)),
        ]),
        SizedBox(height: 6),
        Text('3',
            style: TextStyle(fontFamily: KaalTheme.of(context).type.numberFontFamily, fontSize: 28,
                fontVariations: [FontVariation('wght', 700)],
                color: wc.text, height: 1)),
        Text('items need action',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                color: wc.sub, height: 1.3)),
        const Spacer(),
        Text('Review →',
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                fontWeight: FontWeight.w600,
                color: wc.isGlass ? (plainText ? Colors.white : KaalColors.acc) : KaalColors.acc,
                height: 1)),
      ]),
    );
  }
}

class _InboxMedium extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final plainText = KaalTheme.of(context).colors.plainText;
    final wc = _WCtx.of(context);
    return _WF(
      gradient: const [Color(0xFF0D0F1A), Color(0xFF141626)],
      gradBorder: const Color(0x330A84FF),
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Inbox · 3 items',
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                  fontWeight: FontWeight.w600, color: wc.text, height: 1))),
          Container(
            padding: const EdgeInsets.fromLTRB(6, 2, 6, 2),
            decoration: BoxDecoration(
              color: const Color(0x330A84FF),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text('New',
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: wc.isGlass ? (plainText ? Colors.white : KaalColors.acc) : KaalColors.acc,
                    height: 1)),
          ),
        ]),
        SizedBox(height: 8),
        _InboxItem(dot: KaalColors.q1, title: 'Assignment deadline email', sub: 'Add as Q1 task?'),
        SizedBox(height: 5),
        Opacity(opacity: 0.8,
            child: _InboxItem(dot: KaalColors.q2, title: 'Team standup moved', sub: 'Reschedule?')),
        SizedBox(height: 5),
        Opacity(opacity: 0.8,
            child: _InboxItem(dot: const Color(0xFFBF5AF2),
                title: 'Client feedback received', sub: 'Create task?')),
      ]),
    );
  }
}

class _InboxItem extends StatelessWidget {
  final Color dot;
  final String title, sub;
  const _InboxItem({required this.dot, required this.title, required this.sub});

  @override
  Widget build(BuildContext context) {
    final wc = _WCtx.of(context);
    return Row(children: [
      Container(width: 7, height: 7,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
      SizedBox(width: 7),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                  color: wc.text, height: 1.2)),
          Text(sub,
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                  color: wc.sub, height: 1.3)),
        ]),
      ),
    ]);
  }
}

// ── Checklist · Medium ───────────────────────────────────────────────────────

class _ChecklistMedium extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ff = KaalTheme.of(context).fontFamily;
    final wc = _WCtx.of(context);
    return _WF(
      gradient: const [Color(0xFF0D0F1A), Color(0xFF141626)],
      gradBorder: const Color(0x330A84FF),
      wc: wc,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('🛒 Grocery Shopping',
              style: TextStyle(fontFamily: ff, fontSize: 12,
                  fontWeight: FontWeight.w600, color: wc.text, height: 1))),
          Text('2/5', style: TextStyle(fontFamily: ff, fontSize: 10,
              color: wc.sub, height: 1)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: Stack(children: [
            Container(height: 3, color: const Color(0x1AFFFFFF)),
            FractionallySizedBox(
              widthFactor: 0.4,
              child: Container(height: 3,
                  decoration: BoxDecoration(color: const Color(0xFF0A84FF),
                      borderRadius: BorderRadius.circular(2))),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        _ChecklistItemRow(title: 'Almond milk', done: false),
        const SizedBox(height: 5),
        _ChecklistItemRow(title: 'Greek yogurt', done: false),
        const SizedBox(height: 5),
        _ChecklistItemRow(title: 'Chicken thighs', done: false),
        const SizedBox(height: 5),
        Opacity(opacity: 0.65, child: _ChecklistItemRow(title: 'Protein bars', done: true)),
        const SizedBox(height: 5),
        Opacity(opacity: 0.65, child: _ChecklistItemRow(title: 'Olive oil', done: true)),
      ]),
    );
  }
}

class _ChecklistItemRow extends StatelessWidget {
  final String title;
  final bool done;
  const _ChecklistItemRow({required this.title, required this.done});

  @override
  Widget build(BuildContext context) {
    final wc = _WCtx.of(context);
    return Row(children: [
      Container(
        width: 14, height: 14,
        decoration: BoxDecoration(
          color: done ? const Color(0xFF30D158) : Colors.transparent,
          shape: BoxShape.circle,
          border: Border.all(width: 1,
              color: done ? const Color(0xFF30D158) : const Color(0x44FFFFFF)),
        ),
        child: done ? const Icon(Icons.check, size: 9, color: Colors.white) : null,
      ),
      const SizedBox(width: 7),
      Text(title, style: TextStyle(
        fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12, height: 1,
        color: done ? wc.sub : wc.text,
        decoration: done ? TextDecoration.lineThrough : null,
        decorationColor: wc.sub,
      )),
    ]);
  }
}

class _LockScreenInline extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(width: 0.5, color: const Color(0x1AFFFFFF)),
      ),
      child: Row(children: [
        Row(children: [
          Container(width: 6, height: 6,
              decoration: const BoxDecoration(color: KaalColors.q1, shape: BoxShape.circle)),
          SizedBox(width: 3),
          Container(width: 6, height: 6,
              decoration: const BoxDecoration(color: KaalColors.q2, shape: BoxShape.circle)),
          SizedBox(width: 3),
          Container(width: 6, height: 6,
              decoration: const BoxDecoration(color: KaalColors.q3, shape: BoxShape.circle)),
          SizedBox(width: 3),
          Container(width: 6, height: 6,
              decoration: const BoxDecoration(
                  color: Color(0x33FFFFFF), shape: BoxShape.circle)),
        ]),
        SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('2 Q1 · 4 Q2 active',
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12,
                    fontWeight: FontWeight.w500, color: Colors.white, height: 1.2)),
            Text('TaskEra · 14🔥 streak',
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10,
                    color: Color(0x73FFFFFF), height: 1.3)),
          ]),
        ),
      ]),
    );
  }
}

// ── _WC — widget preview color scheme ────────────────────────────────────────

class _WC {
  final bool isGlass;
  final Color bg;
  final Color text;
  final Color sub;
  final Color bdr;
  const _WC({required this.isGlass, required this.bg, required this.text,
      required this.sub, required this.bdr});

  static const glass = _WC(isGlass: true, bg: Colors.transparent,
      text: Colors.white, sub: Color(0x73FFFFFF), bdr: Colors.transparent);
  static const light = _WC(isGlass: false, bg: Colors.white,
      text: Color(0xFF1C1C1E), sub: Color(0xFF8A8A8E), bdr: Color(0x20000000));
  static const dark = _WC(isGlass: false, bg: Color(0xFF1C1C1E),
      text: Colors.white, sub: Color(0xFF98989A), bdr: Color(0xFF3A3A3C));

  static _WC of(int idx) {
    if (idx == 1) return light;
    if (idx == 2) return dark;
    return glass;
  }
}

// ── _WCtx — widget preview theme context ─────────────────────────────────────

class _WCtx extends InheritedWidget {
  final _WC wc;
  const _WCtx({required this.wc, required super.child});

  static _WC of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_WCtx>()?.wc ?? _WC.glass;

  @override
  bool updateShouldNotify(_WCtx old) => wc != old.wc;
}

// ── _ThemeSelector — Glass / Light / Dark pill ────────────────────────────────

class _ThemeSelector extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelect;
  final KaalColors colors;
  const _ThemeSelector({required this.selected, required this.onSelect,
      required this.colors});

  @override
  Widget build(BuildContext context) {
    final ff = KaalTheme.of(context).fontFamily;
    const labels = ['Glass', 'Light', 'Dark'];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.surf2,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: List.generate(3, (i) {
        final active = selected == i;
        return Expanded(
          child: GestureDetector(
            onTap: () => onSelect(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(vertical: 7),
              decoration: BoxDecoration(
                color: active ? KaalColors.acc : Colors.transparent,
                borderRadius: BorderRadius.circular(7),
              ),
              child: Center(
                child: Text(labels[i],
                    style: TextStyle(fontFamily: ff, fontSize: 12,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active ? Colors.white : colors.ink3, height: 1)),
              ),
            ),
          ),
        );
      })),
    );
  }
}

// ── _WF — theme-aware widget frame ────────────────────────────────────────────

class _WF extends StatelessWidget {
  final double? width;
  final double? height;
  final EdgeInsetsGeometry padding;
  final List<Color> gradient;
  final Color gradBorder;
  final double radius;
  final _WC wc;
  final Widget child;
  const _WF({this.width, this.height,
      this.padding = const EdgeInsets.all(12),
      required this.gradient, required this.gradBorder,
      this.radius = 18,
      required this.wc, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width, height: height,
      padding: padding,
      decoration: wc.isGlass
          ? BoxDecoration(
              gradient: LinearGradient(colors: gradient,
                  begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(width: 0.5, color: gradBorder),
            )
          : BoxDecoration(
              color: wc.bg,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(width: 0.5, color: wc.bdr),
            ),
      child: child,
    );
  }
}

// ── _AddToHomeBtn ─────────────────────────────────────────────────────────────

class _AddToHomeBtn extends StatelessWidget {
  final KaalColors colors;
  final List<String> sizes;
  final String settingsKey;
  const _AddToHomeBtn({required this.colors, required this.sizes, required this.settingsKey});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) => WidgetAddToHomeSheet(colors: colors, sizes: sizes, settingsKey: settingsKey),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: BoxDecoration(
          color: const Color(0x120A84FF),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0x330A84FF), width: 0.5),
        ),
        child: Row(children: [
          Icon(Icons.add_to_home_screen_rounded, color: KaalColors.acc, size: 14),
          SizedBox(width: 7),
          Expanded(
            child: Text('Add to Home Screen',
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily,
                    fontSize: 12, fontWeight: FontWeight.w600,
                    color: KaalColors.acc, height: 1)),
          ),
          Icon(Icons.chevron_right_rounded, color: KaalColors.acc, size: 16),
        ]),
      ),
    );
  }
}

List<String> _sizesFromLabel(String label) {
  if (label.contains('Home + Lock')) return ['Small', 'Lock Screen'];
  if (label.contains('Small')) return ['Small'];
  if (label.contains('Medium')) return ['Medium'];
  if (label.contains('Large')) return ['Large'];
  if (label.contains('Lock Screen')) return ['Lock Screen'];
  if (label.contains('Inline')) return ['Inline'];
  return ['Default'];
}

// ── _AddToHomeSheet ───────────────────────────────────────────────────────────

class WidgetAddToHomeSheet extends StatefulWidget {
  final KaalColors colors;
  final List<String> sizes;
  final String settingsKey;
  const WidgetAddToHomeSheet({required this.colors, required this.sizes, required this.settingsKey});

  @override
  State<WidgetAddToHomeSheet> createState() => _WidgetAddToHomeSheetState();
}

class _WidgetAddToHomeSheetState extends State<WidgetAddToHomeSheet> {
  int _sel = 0;

  @override
  Widget build(BuildContext context) {
    final ff = KaalTheme.of(context).fontFamily;
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
    final isAndroid = Theme.of(context).platform == TargetPlatform.android;
    final safeBot = MediaQuery.of(context).padding.bottom;
    final colors = widget.colors;
    final sizes = widget.sizes;
    final selectedSize = sizes[_sel];

    Future<void> selectSize(int index) async {
      setState(() => _sel = index);
      if (!isAndroid || widget.settingsKey != 'wgt_doThisNow') return;
      final requested = await DtnWidgetBridge.requestPin();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(
        content: Text(requested
            ? 'Add request sent. Confirm in the launcher, then resize it to ${sizes[index]}.'
            : 'Your launcher could not start the add request. Add TaskEra from its widget picker.'),
        behavior: SnackBarBehavior.floating,
      ));
    }

    return Container(
      padding: EdgeInsets.fromLTRB(20, 20, 20, safeBot + 20),
      decoration: BoxDecoration(
        color: colors.surf,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(top: BorderSide(color: colors.bdr, width: 0.5)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start, children: [
        Center(child: Container(width: 36, height: 4,
            decoration: BoxDecoration(color: colors.bdr,
                borderRadius: BorderRadius.circular(2)))),
        SizedBox(height: 16),
        Text('Add to Home Screen',
            style: TextStyle(fontFamily: ff, fontSize: 16,
                fontWeight: FontWeight.w700, color: colors.ink, height: 1.2)),
        SizedBox(height: 10),
        // ── Size selector ────────────────────────────────────────────────────
        Row(children: [
          Text('Size:',
              style: TextStyle(fontFamily: ff, fontSize: 13,
                  fontWeight: FontWeight.w600, color: colors.ink2, height: 1)),
          SizedBox(width: 10),
          for (var i = 0; i < sizes.length; i++) ...[
            GestureDetector(
              onTap: () => selectSize(i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: i == _sel ? const Color(0x200A84FF) : colors.surf2,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: i == _sel ? KaalColors.acc : colors.bdr,
                    width: i == _sel ? 1.0 : 0.5,
                  ),
                ),
                child: Text(sizes[i],
                    style: TextStyle(fontFamily: ff, fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: i == _sel ? KaalColors.acc : colors.ink3,
                        height: 1)),
              ),
            ),
            if (i < sizes.length - 1) SizedBox(width: 6),
          ],
        ]),
        SizedBox(height: 14),
        Text(isIOS
            ? 'Follow these steps on your iPhone:'
            : isAndroid && widget.settingsKey == 'wgt_doThisNow'
                ? 'Select a preferred size; Android controls the final size after placement:'
                : 'Follow these steps on your Android device:',
            style: TextStyle(fontFamily: ff, fontSize: 13,
                color: colors.ink3, height: 1.4)),
        SizedBox(height: 10),
        if (isIOS) ...[
          _Step(n: '1', text: 'Go to your iPhone Home Screen', colors: colors),
          _Step(n: '2', text: 'Long-press on an empty space until icons wiggle', colors: colors),
          _Step(n: '3', text: 'Tap the + icon in the top-left corner', colors: colors),
          _Step(n: '4', text: 'Search for "TaskEra" in the widget picker', colors: colors),
          _Step(n: '5', text: 'Select "$selectedSize" and tap Add Widget', colors: colors),
        ] else if (isAndroid && widget.settingsKey == 'wgt_doThisNow') ...[
          _Step(n: '1', text: 'Tapping a size sends an add request to the launcher.', colors: colors),
          _Step(n: '2', text: 'The launcher may ask for confirmation. Resize the widget to $selectedSize after placing it.', colors: colors),
        ] else if (isAndroid) ...[
          Text('This widget is currently available on iPhone only.',
              style: TextStyle(fontFamily: ff, fontSize: 13, color: colors.ink, height: 1.4)),
        ] else ...[
          Text('Add widgets from your device’s widget picker.',
              style: TextStyle(fontFamily: ff, fontSize: 13, color: colors.ink, height: 1.4)),
        ],
        SizedBox(height: 14),
        Text(isIOS
            ? 'iOS requires adding and removing widgets from the Home Screen. This toggle opens the add steps; it cannot place or remove the widget for you.'
            : isAndroid && widget.settingsKey == 'wgt_doThisNow'
                ? 'Android may require launcher confirmation and does not guarantee the selected size. Turning this off does not remove a widget already on your Home Screen.'
                : isAndroid
                    ? 'This preview is not an Android widget and cannot be added on Android yet.'
                    : 'Add the widget from your device’s widget picker.',
            style: TextStyle(fontFamily: ff, fontSize: 11,
                color: colors.ink3, height: 1.5)),
      ]),
    );
  }
}

class _Step extends StatelessWidget {
  final String n, text;
  final KaalColors colors;
  const _Step({required this.n, required this.text, required this.colors});

  @override
  Widget build(BuildContext context) {
    final ff = KaalTheme.of(context).fontFamily;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 20, height: 20,
          decoration: const BoxDecoration(
            color: Color(0x120A84FF), shape: BoxShape.circle,
            border: Border.fromBorderSide(BorderSide(color: Color(0x330A84FF), width: 0.5)),
          ),
          child: Center(child: Text(n,
              style: TextStyle(fontFamily: ff, fontSize: 10,
                  fontWeight: FontWeight.w700, color: KaalColors.acc, height: 1))),
        ),
        SizedBox(width: 10),
        Expanded(child: Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(text,
              style: TextStyle(fontFamily: ff, fontSize: 13,
                  color: colors.ink, height: 1.4)),
        )),
      ]),
    );
  }
}
