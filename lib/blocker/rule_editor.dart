import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/providers/ai_access_provider.dart';
import '../l10n/app_l10n.dart';
import '../routing/routes.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';
import 'block_rule.dart';
import 'blocker_provider.dart';
import 'blocker_widgets.dart';

String minutesLabel(int m) =>
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

/// Add or edit a rule. [seed] with an empty id is a new rule.
Future<void> showRuleEditor(BuildContext context, BlockRule seed) =>
    showBlockerSheet<void>(context, (_) => _RuleEditor(seed));

class _RuleEditor extends ConsumerStatefulWidget {
  final BlockRule seed;
  const _RuleEditor(this.seed);

  @override
  ConsumerState<_RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends ConsumerState<_RuleEditor> {
  late final BlockRule seed = widget.seed;
  late final _name = TextEditingController(text: seed.name);
  late List<String> _apps = seed.apps;
  late bool _strict = seed.strict;
  late Set<int> _days = {...seed.days};
  late bool _schedule = seed.hasSchedule;
  late int _start = seed.startMin ?? 9 * 60;
  late int _end = seed.endMin ?? 17 * 60;
  late int? _daily = seed.dailyMinutes;
  late int? _reel = seed.reelLimit;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  BlockRule get _rule {
    final now = DateTime.now().microsecondsSinceEpoch;
    return BlockRule(
      id: seed.id.isEmpty ? '$now' : seed.id,
      name: _name.text.trim().isEmpty ? 'Rule' : _name.text.trim(),
      apps: _apps,
      enabled: seed.enabled,
      strict: _strict,
      days: _days,
      startMin: _schedule ? _start : null,
      endMin: _schedule ? _end : null,
      dailyMinutes: _daily,
      reelLimit: _reel,
      createdAt: seed.id.isEmpty ? now : seed.createdAt,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final pro = ref.watch(isProProvider);
    final apps = ref.watch(blockableAppsProvider).valueOrNull ?? const {};
    final reelApps = ref.watch(blockerStatusProvider).valueOrNull?.reelApps ?? const {};
    final error = _rule.error;
    void proGate(VoidCallback change) => pro ? setState(change) : context.push(KaalRoutes.paywall);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: _name,
        style: blockerText(context, 15),
        decoration: InputDecoration(
          hintText: context.tr('Rule name'),
          hintStyle: blockerText(context, 15, color: colors.ink3),
          filled: true,
          fillColor: colors.surf2,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
        ),
      ),
      BlockerRow(context.tr('Apps'),
          detail: _apps.isEmpty ? context.tr('None chosen') : _apps.map((p) => apps[p] ?? p).join(', '),
          trailing: Text('›', style: blockerText(context, 16, color: colors.ink3)),
          onTap: () async {
            final picked = await pickApps(context, apps, _apps);
            if (picked != null && mounted) setState(() => _apps = picked);
          }),
      BlockerSwitchRow(context.tr('Schedule'), value: _schedule, onChanged: (v) => setState(() => _schedule = v)),
      if (_schedule) ...[
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (i, d) in const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].indexed)
            BlockerChip(context.tr(d),
                selected: _days.contains(i + 1),
                onTap: () => setState(() => _days.contains(i + 1) ? _days.remove(i + 1) : _days.add(i + 1))),
        ]),
        BlockerStepper(context.tr('From'),
            value: minutesLabel(_start),
            onLess: () => setState(() => _start = (_start - 15) % 1440),
            onMore: () => setState(() => _start = (_start + 15) % 1440)),
        BlockerStepper(context.tr('To'),
            value: minutesLabel(_end),
            onLess: () => setState(() => _end = (_end - 15) % 1440),
            onMore: () => setState(() => _end = (_end + 15) % 1440)),
      ],
      BlockerSwitchRow(context.tr('Daily time limit'),
          value: _daily != null, onChanged: (v) => setState(() => _daily = v ? 30 : null)),
      if (_daily != null)
        BlockerStepper(context.tr('Minutes a day'),
            value: '$_daily',
            onLess: () => setState(() => _daily = (_daily! - 5).clamp(5, 600)),
            onMore: () => setState(() => _daily = (_daily! + 5).clamp(5, 600))),
      if (reelApps.isNotEmpty) ...[
        BlockerSwitchRow(context.tr('Reel limit'),
            detail: context.tr(pro ? 'Instagram, YouTube and TikTok' : 'Pro'),
            value: _reel != null,
            onChanged: (v) => proGate(() => _reel = v ? 100 : null)),
        if (_reel != null)
          BlockerStepper(context.tr('Reels a day'),
              value: _reel == 0 ? context.tr('Block all') : '$_reel',
              onLess: () => setState(() => _reel = _reel! <= 100 ? 0 : _reel! - 100),
              onMore: () => setState(() => _reel = (_reel! + 100).clamp(100, 1000))),
      ],
      BlockerSwitchRow(context.tr('Strict mode'),
          detail: context.tr(pro ? 'No override, and no edits while it blocks' : 'Pro'),
          value: _strict,
          onChanged: (v) => proGate(() => _strict = v)),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(context.tr(error), style: blockerText(context, 11, color: KaalColors.q1)),
        ),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        if (seed.id.isNotEmpty) ...[
          BlockerChip(context.tr('Delete'), onTap: () {
            ref.read(blockerProvider.notifier).remove(seed.id);
            Navigator.pop(context);
          }),
          const SizedBox(width: 8),
        ],
        Opacity(
          opacity: error == null ? 1 : 0.4,
          child: BlockerChip(context.tr('Save'), selected: true, onTap: () {
            if (error != null) return;
            ref.read(blockerProvider.notifier).save(_rule);
            Navigator.pop(context);
          }),
        ),
      ]),
    ]);
  }
}
