import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/providers/ai_access_provider.dart';
import '../l10n/app_l10n.dart';
import '../routing/routes.dart';
import '../settings/kaal_settings.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';
import '../widgets/add_back_button.dart';
import '../widgets/kaal_top_bar.dart';
import '../widgets/wallpaper_background.dart';
import 'block_rule.dart';
import 'blocker_provider.dart';
import 'blocker_widgets.dart';
import 'rule_editor.dart';

class BlockerScreen extends ConsumerStatefulWidget {
  const BlockerScreen({super.key});

  @override
  ConsumerState<BlockerScreen> createState() => _BlockerScreenState();
}

class _BlockerScreenState extends ConsumerState<BlockerScreen> with WidgetsBindingObserver {
  Map _stats = const {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The user leaves to grant the permission, so check again on return.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(blockerStatusProvider);
      ref.invalidate(blockableAppsProvider);
      _refresh();
    }
  }

  Future<Map> _refresh() async {
    final s = await blockerInvoke<Map>('stats') ?? const {};
    if (mounted) setState(() => _stats = s);
    return s;
  }

  Set<String> _blocking(Map stats) => ((stats['blockingRuleIds'] as List?) ?? const []).cast<String>().toSet();

  /// A strict rule can't be changed while it is blocking.
  Future<bool> _locked(BlockRule r) async {
    final locked = r.strict && ref.read(isProProvider) && _blocking(await _refresh()).contains(r.id);
    if (locked && mounted) {
      await _info(context.tr('Strict mode'), context.tr('You can change this rule once its block ends.'));
    }
    return locked;
  }

  Future<void> _info(String title, String body) => showBlockerSheet<void>(
        context,
        (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: blockerText(c, 16, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(body, style: blockerText(c, 13)),
        ]),
      );

  /// Google Play requires this disclosure and consent before Accessibility settings.
  Future<void> _disclose() => showBlockerSheet<void>(
        context,
        (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(c.tr('Before you turn this on'), style: blockerText(c, 16, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            c.tr('TaskEra uses Android\'s Accessibility service to see which app is in front, and whether '
                'Reels or Shorts are on screen, so it can block what you choose. It reads nothing you type, '
                'and this information stays on your phone. You can turn it off any time in Android settings.'),
            style: blockerText(c, 13),
          ),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            BlockerChip(c.tr('Not now'), onTap: () => Navigator.pop(c)),
            const SizedBox(width: 8),
            BlockerChip(c.tr('I agree'), selected: true, onTap: () {
              Navigator.pop(c);
              blockerInvoke<void>('openSettings');
            }),
          ]),
        ]),
      );

  void _addRule(BlockRule seed) {
    if (!canAddRule(ref.read(blockerProvider).rules, ref.read(isProProvider))) {
      if (ref.read(isProProvider)) {
        _info(context.tr('Rule limit'), context.tr('You can have up to 10 rules.'));
      } else {
        context.push(KaalRoutes.paywall);
      }
      return;
    }
    showRuleEditor(context, seed);
  }

  Future<void> _postMode(Map<String, String> apps) async {
    final state = ref.read(blockerProvider);
    final rules = effectiveRules(state.rules, ref.read(isProProvider));
    final stats = await _refresh();
    if (!mounted) return;
    final blockable = {for (final r in rules) if (r.enabled) ...r.apps};
    final allowed = [
      for (final pkg in blockable)
        if (postModeAllowed(rules, pkg, _blocking(stats), stats['focusOn'] == true)) pkg,
    ];
    if (allowed.isEmpty) {
      return _info(context.tr('Post Mode'),
          context.tr('No app can be unlocked. Strict rules and Focus lock stay locked.'));
    }
    await showBlockerSheet<void>(
        context, (_) => _PostMode({for (final p in allowed) p: apps[p] ?? p}));
  }

  String _summary(BlockRule r, Map<String, String> apps) => [
        r.apps.map((p) => apps[p] ?? p).join(', '),
        if (r.hasSchedule) '${minutesLabel(r.startMin!)}–${minutesLabel(r.endMin!)}',
        if (r.dailyMinutes != null) '${r.dailyMinutes} ${context.tr('min a day')}',
        if (r.reelLimit != null)
          r.reelLimit == 0 ? context.tr('No reels') : '${r.reelLimit} ${context.tr('reels a day')}',
        if (r.strict) context.tr('Strict'),
      ].join(' · ');

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 2, 0, 6),
        child: Text(text.toUpperCase(),
            style: blockerText(context, 9, color: KaalTheme.of(context).colors.ink3, weight: FontWeight.w700)),
      );

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final blocker = ref.watch(blockerProvider);
    final notifier = ref.read(blockerProvider.notifier);
    final status = ref.watch(blockerStatusProvider).valueOrNull ?? const BlockerStatus();
    final apps = ref.watch(blockableAppsProvider).valueOrNull ?? const <String, String>{};
    final pro = ref.watch(isProProvider);
    final enforced = {
      for (final r in effectiveRules(blocker.rules, pro))
        if (r.enabled) r.id,
    };
    final used = (_stats['usedSec'] as Map?) ?? const {};
    final reels = (_stats['reels'] as Map?) ?? const {};
    final seenApps = {...used.keys, ...reels.keys}.cast<String>();
    final chevron = Text('›', style: blockerText(context, 16, color: colors.ink3));

    return Stack(children: [
      Positioned.fill(child: WallpaperBackground(wallpaper: ref.watch(kaalSettingsProvider).wallpaper)),
      Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KaalTopBar(
            title: context.tr('App blocker'),
            subtitle: context.tr('Keep your time for what matters'),
            leading: AddBackButton(onTap: () => Navigator.of(context).pop()),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(12, 8, 12, MediaQuery.of(context).padding.bottom + 24),
              children: [
                if (blocker.unreadable)
                  BlockerCard(children: [
                    BlockerRow(context.tr('Your rules couldn\'t be read'),
                        detail: context.tr('Nothing is blocked. Please set them up again.')),
                  ]),
                if (!status.enabled)
                  BlockerCard(children: [
                    BlockerRow(
                      context.tr(blocker.rules.isEmpty && !blocker.focusLock ? 'Set up the blocker' : 'Blocking is off'),
                      detail: context.tr('Allow the Accessibility service so TaskEra can block apps.'),
                      trailing: BlockerChip(context.tr('Allow'), selected: true, onTap: _disclose),
                      onTap: _disclose,
                    ),
                  ]),
                _label(context.tr('Rules')),
                BlockerCard(children: [
                  for (final r in blocker.rules)
                    BlockerRow(
                      r.name,
                      detail: enforced.contains(r.id) || !r.enabled
                          ? _summary(r, apps)
                          : context.tr('Off without Pro'),
                      onTap: () async {
                        if (!await _locked(r) && context.mounted) showRuleEditor(context, r);
                      },
                      trailing: BlockerChip(context.tr(r.enabled ? 'On' : 'Off'), selected: r.enabled, onTap: () async {
                        if (!await _locked(r)) notifier.save(r.copyWith(enabled: !r.enabled));
                      }),
                    ),
                  BlockerRow(context.tr('Add a rule'),
                      trailing: chevron,
                      onTap: () => _addRule(const BlockRule(id: '', name: '', apps: [], dailyMinutes: 30))),
                ]),
                _label(context.tr('Sleep presets')),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final p in sleepPresets)
                    BlockerChip('${context.tr(p.name)}  ${minutesLabel(p.startMin!)}', onTap: () => _addRule(p)),
                ]),
                const SizedBox(height: 11),
                _label(context.tr('Focus')),
                BlockerCard(children: [
                  BlockerSwitchRow(context.tr('Focus lock'),
                      detail: context.tr('Block apps during a Pomodoro or focus session'),
                      value: blocker.focusLock,
                      onChanged: (v) => notifier.setFocus(lock: v)),
                  BlockerRow(context.tr('Apps to lock'),
                      detail: blocker.focusApps.isEmpty
                          ? context.tr('None chosen')
                          : blocker.focusApps.map((p) => apps[p] ?? p).join(', '),
                      trailing: chevron,
                      onTap: () async {
                        final picked = await pickApps(context, apps, blocker.focusApps);
                        if (picked != null) notifier.setFocus(apps: picked);
                      }),
                  BlockerRow(context.tr('Post Mode'),
                      detail: context.tr('Unlock one app for a few minutes to post'),
                      trailing: chevron,
                      onTap: () => _postMode(apps)),
                ]),
                _label(context.tr('Today')),
                BlockerCard(children: [
                  BlockerRow(context.tr('Blocks resisted'),
                      trailing: Text('${_stats['resisted'] ?? 0}',
                          style: blockerText(context, 13, color: KaalColors.q2))),
                  BlockerRow(context.tr('Overrides used'),
                      trailing: Text('${_stats['overrides'] ?? 0}', style: blockerText(context, 13))),
                  for (final pkg in seenApps)
                    BlockerRow(apps[pkg] ?? pkg,
                        trailing: Text(
                          [
                            '${((used[pkg] ?? 0) as int) ~/ 60} ${context.tr('min')}',
                            if (reels[pkg] != null) '${reels[pkg]} ${context.tr('reels')}',
                          ].join(' · '),
                          style: blockerText(context, 12, color: colors.ink3),
                        )),
                ]),
              ],
            ),
          ),
        ]),
      ),
    ]);
  }
}

/// Pick an app and a length, wait 30 seconds, then unlock.
class _PostMode extends StatefulWidget {
  final Map<String, String> apps;
  const _PostMode(this.apps);

  @override
  State<_PostMode> createState() => _PostModeState();
}

class _PostModeState extends State<_PostMode> {
  late String _pkg = widget.apps.keys.first;
  int _minutes = 5;
  int? _wait; // seconds left, null before starting
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    setState(() => _wait = 30);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) async {
      if (_wait! > 1) return setState(() => _wait = _wait! - 1);
      t.cancel();
      await blockerInvoke<void>('unlock', {'pkg': _pkg, 'minutes': _minutes});
      if (mounted) Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final waiting = _wait != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('Post Mode'), style: blockerText(context, 16, weight: FontWeight.w700)),
      const SizedBox(height: 10),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final a in widget.apps.entries)
          BlockerChip(a.value, selected: a.key == _pkg, onTap: () => waiting ? null : setState(() => _pkg = a.key)),
      ]),
      const SizedBox(height: 10),
      Wrap(spacing: 6, children: [
        for (final m in const [5, 10, 15, 30])
          BlockerChip('$m ${context.tr('min')}',
              selected: m == _minutes, onTap: () => waiting ? null : setState(() => _minutes = m)),
      ]),
      const SizedBox(height: 14),
      Align(
        alignment: Alignment.centerRight,
        child: BlockerChip(waiting ? '${context.tr('Unlocking in')} $_wait' : context.tr('Unlock'),
            selected: true, onTap: () => waiting ? null : _start()),
      ),
    ]);
  }
}
