import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/community_provider.dart';
import '../../data/providers/rewards_provider.dart' show offerTypeLabel;
import '../../domain/rewards/challenges.dart';
import '../../l10n/app_l10n.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/kaal_pressable.dart';
import '../../widgets/kaal_sheet.dart';
import '../../widgets/kaal_sub_header.dart';
import '../../widgets/tinted_card.dart';

/// Community feed (B7, migration 020): pseudonymous posts the server built
/// from real redemptions and challenge rewards. No free text anywhere.
class CommunityScreen extends ConsumerWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = KaalTheme.of(context);
    final feed = ref.watch(communityFeedProvider);
    final me = ref.watch(myPseudonymProvider).valueOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      KaalSubHeader(title: context.tr('Community'), subtitle: context.tr('Shared by choice')),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
          children: [
            if (me != null) ...[
              LinkRow(
                icon: Icons.badge_outlined,
                label: context.trf('You appear as {name}', {'name': me}),
                onTap: () => _editPseudonym(context, ref, me),
              ),
              const SizedBox(height: 8),
            ],
            const _BankCard(),
            const SizedBox(height: 8),
            const _LeaderboardCard(),
            const SizedBox(height: 12),
            Text(context.tr('Posts show a pseudonym, the challenge or reward and its coins. '
                'Never your tasks, habits, notes, email or location. All activity is self-reported.'),
                style: t.type.label.copyWith(color: t.colors.ink3, height: 1.35)),
            const SizedBox(height: 12),
            ...switch (feed) {
              AsyncData(:final value) when value == null =>
                [_note(context, context.tr('Sign in to see the community.'))],
              AsyncData(:final value) when value!.isEmpty =>
                [_note(context, context.tr('No shared rewards yet. Share one from a reward or challenge.'))],
              AsyncData(:final value) => [
                  for (final p in value!) ...[
                    _PostCard(post: p, onTap: () => _openPost(context, ref, p)),
                    const SizedBox(height: 8),
                  ],
                ],
              AsyncError() => [_note(context, context.tr('Something went wrong. Try again.'))],
              _ => [const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator(strokeWidth: 2)))],
            },
          ],
        ),
      ),
    ]);
  }

  Widget _note(BuildContext context, String text) {
    final t = KaalTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Text(text, textAlign: TextAlign.center, style: t.type.body.copyWith(color: t.colors.ink3)),
    );
  }

  Future<void> _editPseudonym(BuildContext context, WidgetRef ref, String current) async {
    final saved = await showCommunitySheet<bool>(context, (sheet) => _PseudonymForm(current: current));
    if (saved == true) ref.invalidate(myPseudonymProvider);
    if (saved == true) ref.invalidate(communityFeedProvider);
  }

  Future<void> _openPost(BuildContext context, WidgetRef ref, CommunityPost p) async {
    final changed = await showCommunitySheet<bool>(context, (sheet) => _PostActions(post: p));
    if (changed == true) ref.invalidate(communityFeedProvider);
  }
}

/// Headline for a post, e.g. "Weekly fitness · 4 days · 15 coins".
String postHeadline(BuildContext context, CommunityPost p) {
  if (p.kind == 'challenge') {
    final title = kChallenges.any((c) => c.id == p.challenge)
        ? context.tr(challengeById(p.challenge!).title) : (p.challenge ?? '');
    return '$title · ${context.trf('{n} days', {'n': p.units ?? 0})} · ${context.trf('{n} coins', {'n': p.rpEarned ?? 0})}';
  }
  return '${p.offerTitle ?? ''} · ${context.trf('{n} coins', {'n': p.rpCost ?? 0})}';
}

/// Claim status shown honestly: only merchant-confirmed states say more than
/// "Code issued".
String claimStatusLabel(String? status) => switch (status) {
      'delivered' => 'Delivered',
      'redeemed' => 'Redeemed',
      'expired' => 'Expired',
      _ => 'Code issued',
    };

class _PostCard extends StatelessWidget {
  final CommunityPost post;
  final VoidCallback onTap;
  const _PostCard({required this.post, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    final p = post;
    final sub = p.kind == 'claim'
        ? [context.tr(offerTypeLabel(p.offerType)), if (p.merchantName != null) p.merchantName!,
            context.tr(claimStatusLabel(p.claimStatus))].join(' · ')
        : context.tr('Challenge completed');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: TintedCard(
        color: p.kind == 'challenge' ? t.colors.successFg : t.colors.accent,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(p.pseudonym, style: t.type.bodyMedium.copyWith(color: t.colors.ink))),
            if (p.isMine) Text(context.tr('You'), style: t.type.label.copyWith(color: t.colors.ink3)),
            const SizedBox(width: 8),
            Text(MaterialLocalizations.of(context).formatShortMonthDay(p.at),
                style: t.type.label.copyWith(color: t.colors.ink3)),
          ]),
          const SizedBox(height: 4),
          Text(postHeadline(context, p), style: t.type.body.copyWith(color: t.colors.ink)),
          const SizedBox(height: 2),
          Text(sub, style: t.type.label.copyWith(color: t.colors.ink2)),
          if (p.disclosure != null && p.disclosure!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(p.disclosure!, style: t.type.label.copyWith(color: t.colors.ink3)),
          ],
        ]),
      ),
    );
  }
}

/// Sheet chrome shared by the community sheets.
Future<T?> showCommunitySheet<T>(BuildContext context, WidgetBuilder body) {
  final t = KaalTheme.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0xB3000000),
    builder: (sheet) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(sheet).viewInsets.bottom),
      child: Container(
        margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        child: KaalSheetSurface(
          borderRadius: BorderRadius.circular(22),
          child: Container(
            padding: EdgeInsets.fromLTRB(18, 18, 18, 16 + MediaQuery.of(sheet).padding.bottom),
            decoration: BoxDecoration(
              color: t.colors.surf,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(width: 0.5, color: t.colors.bdr),
            ),
            child: body(sheet),
          ),
        ),
      ),
    ),
  );
}

const _errorText = {
  'community_disabled': "Community isn't open yet.",
  'rate_limited': 'Too many tries. Wait a few minutes and try again.',
  'not_found': 'This post is no longer available.',
  'pseudonym_invalid': 'Use 3–20 letters, numbers, spaces, _ or -.',
  'pseudonym_not_allowed': "That name isn't allowed. Try another.",
  'pseudonym_taken': 'That name is taken. Try another.',
  'network': 'Something went wrong. Try again.',
};

class _SheetButton extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback? onTap;
  const _SheetButton({required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return KaalPressable(
      onTap: onTap ?? () {},
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withAlpha(0x12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(width: 0.5, color: color.withAlpha(0x33)),
        ),
        child: Text(label, style: t.type.bodyMedium.copyWith(color: t.colors.textOrPlain(color))),
      ),
    );
  }
}

class _PostActions extends StatefulWidget {
  final CommunityPost post;
  const _PostActions({required this.post});
  @override
  State<_PostActions> createState() => _PostActionsState();
}

class _PostActionsState extends State<_PostActions> {
  bool _busy = false;
  String? _error, _done;

  Future<void> _run(Future<void> Function() f, String doneText, {bool close = false}) async {
    setState(() { _busy = true; _error = null; });
    try {
      await f();
      if (!mounted) return;
      if (close) return Navigator.of(context).pop(true);
      setState(() { _busy = false; _done = doneText; });
    } on CommunityFailure catch (e) {
      if (mounted) setState(() { _busy = false; _error = _errorText[e.code]; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    final p = widget.post;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(p.pseudonym, style: t.type.section.copyWith(color: t.colors.ink)),
      const SizedBox(height: 4),
      Text(postHeadline(context, p), style: t.type.bodyMedium.copyWith(color: t.colors.ink2)),
      const SizedBox(height: 14),
      if (_done != null)
        Text(context.tr(_done!), style: t.type.body.copyWith(color: t.colors.ink2))
      else if (p.isMine)
        _SheetButton(label: context.tr('Hide this post'), color: t.colors.ink3,
            onTap: _busy ? null : () => _run(() => hidePost(p.id), 'Hidden', close: true))
      else ...[
        Text(context.tr('Report this post'), style: t.type.label.copyWith(color: t.colors.ink3)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (code, label) in const [('spam', 'Spam'), ('offensive', 'Offensive name'),
              ('misleading', 'Misleading'), ('other', 'Other')])
            GestureDetector(
              onTap: _busy ? null : () => _run(() => reportPost(p.id, code), 'Thanks. We review every report.'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(width: 0.5, color: t.colors.bdr),
                ),
                child: Text(context.tr(label), style: t.type.label.copyWith(color: t.colors.ink)),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        _SheetButton(label: context.trf('Block {name}', {'name': p.pseudonym}), color: KaalColors.q1,
            onTap: _busy ? null : () => _run(() => blockAuthor(p.id), 'Blocked', close: true)),
      ],
      if (_error != null) ...[
        const SizedBox(height: 8),
        Text(context.tr(_error!), style: t.type.label.copyWith(color: t.colors.textOrPlain(KaalColors.q1))),
      ],
    ]);
  }
}

class _PseudonymForm extends StatefulWidget {
  final String current;
  const _PseudonymForm({required this.current});
  @override
  State<_PseudonymForm> createState() => _PseudonymFormState();
}

class _PseudonymFormState extends State<_PseudonymForm> {
  late final _c = TextEditingController(text: widget.current);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() { _busy = true; _error = null; });
    try {
      await setPseudonym(_c.text);
      if (mounted) Navigator.of(context).pop(true);
    } on CommunityFailure catch (e) {
      if (mounted) setState(() { _busy = false; _error = _errorText[e.code]; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('Your pseudonym'), style: t.type.section.copyWith(color: t.colors.ink)),
      const SizedBox(height: 4),
      Text(context.tr('Shown on posts you share. Never your real name.'),
          style: t.type.label.copyWith(color: t.colors.ink3)),
      const SizedBox(height: 12),
      Container(
        decoration: BoxDecoration(
          color: t.colors.surf2,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(width: 0.5, color: t.colors.bdr0),
        ),
        child: TextField(
          controller: _c,
          maxLength: 20,
          autofocus: true,
          onSubmitted: (_) => _busy ? null : _save(),
          style: t.type.body.copyWith(color: t.colors.ink),
          cursorColor: KaalColors.acc,
          decoration: const InputDecoration(
            border: InputBorder.none, isDense: true, counterText: '',
            contentPadding: EdgeInsets.fromLTRB(14, 12, 14, 12),
          ),
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: 8),
        Text(context.tr(_error!), style: t.type.label.copyWith(color: t.colors.textOrPlain(KaalColors.q1))),
      ],
      const SizedBox(height: 12),
      _SheetButton(label: context.tr('Save'), color: t.colors.accent, onTap: _busy ? null : _save),
    ]);
  }
}

/// "Share to community" for a result sheet. Off until tapped; the caption
/// says exactly what becomes visible.
class ShareToCommunityButton extends StatefulWidget {
  final Future<void> Function() share;
  const ShareToCommunityButton({super.key, required this.share});
  @override
  State<ShareToCommunityButton> createState() => _ShareToCommunityButtonState();
}

class _ShareToCommunityButtonState extends State<ShareToCommunityButton> {
  bool _busy = false, _shared = false;
  String? _error;

  Future<void> _go() async {
    setState(() { _busy = true; _error = null; });
    try {
      await widget.share();
      if (mounted) setState(() { _busy = false; _shared = true; });
    } on CommunityFailure catch (e) {
      if (mounted) setState(() { _busy = false; _error = _errorText[e.code]; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _SheetButton(
        label: context.tr(_shared ? 'Shared to community' : 'Share to community'),
        color: t.colors.successFg,
        onTap: _busy || _shared ? null : _go,
      ),
      const SizedBox(height: 4),
      Text(context.tr('Shows your pseudonym, this reward or challenge and its coins. You can hide it later.'),
          style: t.type.label.copyWith(color: t.colors.ink3)),
      if (_error != null) ...[
        const SizedBox(height: 4),
        Text(context.tr(_error!), style: t.type.label.copyWith(color: t.colors.textOrPlain(KaalColors.q1))),
      ],
    ]);
  }
}

/// 033: community Coin bank. Unused daily Coins of Pro users pool here; a Pro user
/// at the monthly cap can claim up to 50 a day.
class _BankCard extends ConsumerStatefulWidget {
  const _BankCard();
  @override
  ConsumerState<_BankCard> createState() => _BankCardState();
}

class _BankCardState extends ConsumerState<_BankCard> {
  bool _busy = false;
  String? _msg;

  Future<void> _claim() async {
    final claimed = context.trf('You claimed {n} coins', {'n': '%'});
    final t = context.tr;
    setState(() { _busy = true; _msg = null; });
    try {
      final n = await claimCoinBank();
      _msg = claimed.replaceFirst('%', '$n');
    } on CommunityFailure catch (e) {
      _msg = t(_why(e.code));
    }
    ref.invalidate(coinBankProvider);
    if (mounted) setState(() => _busy = false);
  }

  static String _why(String code) => switch (code) {
        'pro_required' => 'Only Pro members can claim from the bank',
        'cap_not_reached' => 'Reach the monthly cap to claim from the bank',
        'daily_claim_limit' => 'You have claimed today\'s limit',
        'bank_empty' => 'The bank is empty right now',
        _ => 'Something went wrong. Try again.',
      };

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    final b = ref.watch(coinBankProvider).valueOrNull;
    if (b == null) return const SizedBox.shrink();
    return TintedCard(
      color: t.colors.accent,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(context.tr('Community coin bank'), style: t.type.bodyMedium.copyWith(color: t.colors.ink)),
        const SizedBox(height: 2),
        Text(context.trf('{n} coins waiting', {'n': b.balance}), style: t.type.body.copyWith(color: t.colors.ink)),
        const SizedBox(height: 4),
        Text(context.trf('Coins left unearned each month go to the bank. Reach the monthly cap ({done}/{cap}) to claim up to {limit} a day.',
            {'done': b.earnedMonth, 'cap': b.cap, 'limit': b.claimLimit}),
            style: t.type.label.copyWith(color: t.colors.ink3, height: 1.35)),
        if (b.canClaim || _msg != null) const SizedBox(height: 8),
        if (b.canClaim)
          KaalPressable(
            onTap: _busy ? null : _claim,
            child: Text(context.tr('Claim from the bank'), style: t.type.bodyMedium.copyWith(color: t.colors.accent)),
          ),
        if (_msg != null) Text(_msg!, style: t.type.label.copyWith(color: t.colors.ink3)),
      ]),
    );
  }
}

/// 033: weekly Coins leaderboard. Opt-in, pseudonyms only, Pro members only.
class _LeaderboardCard extends ConsumerWidget {
  const _LeaderboardCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = KaalTheme.of(context);
    final rows = ref.watch(leaderboardProvider).valueOrNull;
    final on = ref.watch(leaderboardOptInProvider).valueOrNull ?? false;
    if (rows == null) return const SizedBox.shrink();
    return TintedCard(
      color: t.colors.successFg,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.tr('Weekly leaderboard'), style: t.type.bodyMedium.copyWith(color: t.colors.ink)),
        const SizedBox(height: 2),
        Text(context.tr('Coins earned this week, resetting Monday. Pro members who opt in appear under their pseudonym.'),
            style: t.type.label.copyWith(color: t.colors.ink3, height: 1.35)),
        const SizedBox(height: 8),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              SizedBox(width: 28, child: Text('${r.rank}', style: t.type.label.copyWith(color: t.colors.ink3))),
              Expanded(child: Text(r.isMe ? '${r.pseudonym} · ${context.tr('You')}' : r.pseudonym,
                  style: t.type.body.copyWith(color: t.colors.ink))),
              Text('${r.coins}', style: t.type.bodyMedium.copyWith(color: t.colors.ink)),
            ]),
          ),
        if (rows.isEmpty)
          Text(context.tr('No one is on the board yet.'), style: t.type.label.copyWith(color: t.colors.ink3)),
        const SizedBox(height: 8),
        KaalPressable(
          onTap: () async {
            await setLeaderboard(!on).catchError((_) {});
            ref.invalidate(leaderboardOptInProvider);
            ref.invalidate(leaderboardProvider);
          },
          child: Text(context.tr(on ? 'Leave the leaderboard' : 'Join the leaderboard'),
              style: t.type.bodyMedium.copyWith(color: t.colors.accent)),
        ),
      ]),
    );
  }
}
