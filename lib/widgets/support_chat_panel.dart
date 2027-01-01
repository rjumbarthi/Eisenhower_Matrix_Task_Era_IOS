import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/providers/app_version_provider.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';
import '../l10n/now.dart';

/// The support account. Signing in with it turns this panel into the team
/// inbox (server enforces this too — see supabase/functions/support-message).
const kSupportAdminEmail = 'taskera_support@port443.llc';

/// Inline two-way support chat shown in Settings → "Message the team".
///
/// • Regular users / guests: a chat with the TaskEra team. Each message
///   notifies the team by email; replies appear here in-app. Users never get
///   emails.
/// • Support account: a team inbox — all conversations, tap one to reply.
class SupportChatPanel extends ConsumerStatefulWidget {
  const SupportChatPanel({super.key});

  @override
  ConsumerState<SupportChatPanel> createState() => _SupportChatPanelState();
}

class _Msg {
  final int id;
  final bool fromTeam;
  final String text;
  final DateTime at;
  const _Msg(this.id, this.fromTeam, this.text, this.at);
  static _Msg fromJson(Map j) => _Msg(
        (j['id'] as num).toInt(),
        j['sender'] == 'team',
        j['message'] as String,
        DateTime.parse(j['created_at'] as String).toLocal(),
      );
}

class _Thread {
  final String key;
  final String who;
  final String last;
  final bool lastFromTeam;
  final DateTime at;
  final int unread;
  const _Thread(this.key, this.who, this.last, this.lastFromTeam, this.at, this.unread);
}

class _SupportChatPanelState extends ConsumerState<SupportChatPanel> {
  static const _kGuestThread = 'support.threadKey';

  final _msgCtrl = TextEditingController();
  Timer? _poll;
  String? _guestKey;
  List<_Msg> _msgs = const [];
  List<_Thread> _threads = const [];
  String? _openThread; // admin: conversation being viewed
  bool _loading = true;
  bool _sending = false;
  String? _error;

  User? get _user => Supabase.instance.client.auth.currentUser;
  bool get _isAdmin => (_user?.email ?? '').toLowerCase() == kSupportAdminEmail;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (_user == null) {
      final prefs = await SharedPreferences.getInstance();
      var k = prefs.getString(_kGuestThread);
      if (k == null) {
        k = 'g:${_uuidV4()}';
        await prefs.setString(_kGuestThread, k);
      }
      _guestKey = k;
    }
    await _refresh();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _refresh(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _msgCtrl.dispose();
    super.dispose();
  }

  static String _uuidV4() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  String get _platform {
    if (kIsWeb) return 'web';
    if (Platform.isIOS) return 'ios';
    if (Platform.isAndroid) return 'android';
    return Platform.operatingSystem;
  }

  Future<Map> _call(Map<String, dynamic> body) async {
    try {
      final res = await Supabase.instance.client.functions
          .invoke('support-message', body: body);
      final d = res.data;
      if (d is Map && d['ok'] == true) return d;
      throw Exception(d is Map ? d['error'] : trNow('Request failed'));
    } on FunctionException catch (e) {
      final d = e.details;
      throw Exception(d is Map ? d['error'] : trNow('Check your connection'));
    }
  }

  Future<void> _refresh({bool silent = false}) async {
    if (!mounted) return;
    if (!silent) setState(() => _loading = true);
    try {
      if (_isAdmin && _openThread == null) {
        final d = await _call({'action': 'admin_threads'});
        final list = (d['threads'] as List).cast<Map>().map((t) => _Thread(
              t['thread_key'] as String,
              (t['email'] as String?) ?? 'Guest',
              t['last_message'] as String,
              t['last_sender'] == 'team',
              DateTime.parse(t['last_at'] as String).toLocal(),
              (t['unread'] as num).toInt(),
            )).toList();
        if (mounted) setState(() { _threads = list; _error = null; });
      } else {
        final d = await _call(_isAdmin
            ? {'action': 'admin_thread', 'thread_key': _openThread}
            : {'action': 'thread', 'thread_key': _guestKey});
        final list = (d['messages'] as List).cast<Map>().map(_Msg.fromJson).toList();
        if (mounted) setState(() { _msgs = list; _error = null; });
      }
    } catch (e) {
      if (mounted && !silent) setState(() => _error = _clean(e));
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  static String _clean(Object e) => e.toString().replaceFirst('Exception: ', '');

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() { _sending = true; _error = null; });
    try {
      final d = await _call(_isAdmin
          ? {'action': 'admin_reply', 'thread_key': _openThread, 'message': text}
          : {
              'action': 'send',
              'thread_key': _guestKey,
              'message': text,
              'platform': _platform,
              'app_version': ref.read(appVersionProvider).valueOrNull ?? '',
            });
      _msgCtrl.clear();
      if (mounted) setState(() => _msgs = [..._msgs, _Msg.fromJson(d['message'] as Map)]);
    } catch (e) {
      if (mounted) setState(() => _error = _clean(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _openConversation(String? key) {
    setState(() { _openThread = key; _msgs = const []; _error = null; });
    _refresh();
  }

  static String _time(DateTime t) {
    final now = DateTime.now();
    final hm = '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
    if (t.year == now.year && t.month == now.month && t.day == now.day) return hm;
    return '${t.month}/${t.day} · $hm';
  }

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final font = KaalTheme.of(context).fontFamily;
    TextStyle st(double size, Color c, {FontWeight w = FontWeight.w400, double h = 1.35}) =>
        TextStyle(fontFamily: font, fontSize: size, color: KaalTheme.of(context).colors.textOrPlain(c), fontWeight: w, height: h);

    final children = <Widget>[];

    if (_isAdmin && _openThread == null) {
      // ── Team inbox ────────────────────────────────────────────────────────
      children.add(Row(children: [
        Expanded(child: Text(trNowN(_threads.length, "Team inbox · {n} conversation", "Team inbox · {n} conversations"),
            style: st(12, colors.ink3))),
        Semantics(button: true, label: trNow('Refresh'), child: GestureDetector(onTap: _refresh,
            child: Icon(Icons.refresh_rounded, size: 18, color: colors.ink3))),
      ]));
      children.add(const SizedBox(height: 6));
      if (_threads.isEmpty && !_loading) {
        children.add(Padding(padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(trNow("No messages yet."), style: st(13, colors.ink3))));
      }
      for (final t in _threads) {
        children.add(Semantics(button: true, child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openConversation(t.key),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.who, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: st(13, colors.ink, w: t.unread > 0 ? FontWeight.w700 : FontWeight.w500)),
                const SizedBox(height: 2),
                Text('${t.lastFromTeam ? 'You: ' : ''}${t.last}', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: st(12, colors.ink3)),
              ])),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(_time(t.at), style: st(10, colors.ink3)),
                if (t.unread > 0) ...[
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: KaalColors.acc, borderRadius: BorderRadius.circular(8)),
                    child: Text('${t.unread}', style: st(10, Colors.white, w: FontWeight.w700)),
                  ),
                ],
              ]),
            ]),
          ),
        )));
      }
    } else {
      // ── Conversation ──────────────────────────────────────────────────────
      if (_isAdmin) {
        final who = _threads.where((t) => t.key == _openThread).map((t) => t.who).firstOrNull ?? trNow("Conversation");
        children.add(Semantics(button: true, child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openConversation(null),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(trfNow("‹ Inbox  ·  {who}", {'who': who}), style: st(12, KaalColors.acc2, w: FontWeight.w600)),
          ),
        )));
      } else {
        children.add(Text(trNow("👋 Hi! Ask the TaskEra team anything — bugs, ideas, help. Our replies show up right here."), style: st(12, colors.ink3, h: 1.5)));
        children.add(const SizedBox(height: 10));
      }

      for (final m in _msgs) {
        // "Mine" = right side: the user's own messages, or the team's when admin.
        final mine = _isAdmin ? m.fromTeam : !m.fromTeam;
        children.add(Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Container(
              padding: const EdgeInsets.fromLTRB(11, 8, 11, 8),
              decoration: BoxDecoration(
                color: mine ? const Color(0x120A84FF) : colors.surf2,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(14), topRight: const Radius.circular(14),
                  bottomLeft: Radius.circular(mine ? 14 : 4),
                  bottomRight: Radius.circular(mine ? 4 : 14),
                ),
                border: Border.all(width: 0.5, color: mine ? const Color(0x330A84FF) : colors.bdr0),
              ),
              child: Text(m.text, style: st(13, colors.ink)),
            ),
          ),
        ));
        children.add(Padding(
          padding: const EdgeInsets.only(top: 3, bottom: 8),
          child: Text(
            '${m.fromTeam ? 'TaskEra team' : (_isAdmin ? 'User' : 'You')} · ${_time(m.at)}',
            textAlign: mine ? TextAlign.right : TextAlign.left,
            style: st(10, colors.ink3),
          ),
        ));
      }

      children.add(Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: TextField(
            controller: _msgCtrl,
            minLines: 1,
            maxLines: 5,
            maxLength: 4000,
            buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
            textCapitalization: TextCapitalization.sentences,
            style: st(13, colors.ink),
            decoration: InputDecoration(
              hintText: _isAdmin ? trNow("Reply as TaskEra team…") : trNow("Message the team…"),
              hintStyle: st(13, colors.ink3),
              isDense: true,
              filled: true,
              fillColor: colors.surf2,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(width: 0.5, color: colors.bdr0),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: const BorderSide(width: 0.5, color: Color(0x660A84FF)),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Semantics(button: true, label: trNow('Send'), child: GestureDetector(
          onTap: _sending ? null : _send,
          child: Container(
            width: 34, height: 34,
            decoration: const BoxDecoration(color: KaalColors.acc, shape: BoxShape.circle),
            child: Center(
              child: _sending
                  ? const SizedBox(width: 14, height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.arrow_upward_rounded, size: 18, color: Colors.white),
            ),
          ),
        )),
      ]));
    }

    if (_loading && _msgs.isEmpty && _threads.isEmpty) {
      children.add(const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Center(child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))),
      ));
    }
    if (_error != null) {
      children.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(_error!, style: st(11, const Color(0xFFFF453A))),
      ));
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}
