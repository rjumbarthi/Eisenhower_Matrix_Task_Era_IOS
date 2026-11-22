import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/providers/app_version_provider.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';

/// Inline, one-way "Message the team" chat shown inside Settings → Feedback.
///
/// The user only ever sends: each message goes to the `support-message` edge
/// function, which stores it and emails the team (Resend) with reply_to set to
/// the user's address. Replies arrive in the user's email, never in-app.
/// Sent history is kept on-device so the thread survives restarts.
class SupportChatPanel extends ConsumerStatefulWidget {
  const SupportChatPanel({super.key});

  @override
  ConsumerState<SupportChatPanel> createState() => _SupportChatPanelState();
}

class _Sent {
  final String text;
  final DateTime at;
  const _Sent(this.text, this.at);
  Map<String, dynamic> toJson() => {'t': text, 'at': at.toIso8601String()};
  static _Sent fromJson(Map<String, dynamic> j) =>
      _Sent(j['t'] as String, DateTime.parse(j['at'] as String));
}

class _SupportChatPanelState extends ConsumerState<SupportChatPanel> {
  static const _kHistory = 'support.sent';
  static const _kGuestEmail = 'support.guestEmail';
  static final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  final _msgCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  List<_Sent> _history = const [];
  bool _sending = false;
  String? _error;

  String? get _accountEmail => Supabase.instance.client.auth.currentUser?.email;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_kHistory) ?? const [];
    final list = <_Sent>[];
    for (final s in raw) {
      try {
        list.add(_Sent.fromJson(jsonDecode(s) as Map<String, dynamic>));
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _history = list;
      _emailCtrl.text = prefs.getString(_kGuestEmail) ?? '';
    });
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  String get _platform {
    if (kIsWeb) return 'web';
    if (Platform.isIOS) return 'ios';
    if (Platform.isAndroid) return 'android';
    return Platform.operatingSystem;
  }

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || _sending) return;
    final email = _accountEmail ?? _emailCtrl.text.trim();
    if (!_emailRe.hasMatch(email)) {
      setState(() => _error = 'Add your email so we can reply');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'support-message',
        body: {
          'message': text,
          'email': email,
          'platform': _platform,
          'app_version': ref.read(appVersionProvider).valueOrNull ?? '',
        },
      );
      final data = res.data;
      if (data is Map && data['ok'] == true) {
        final prefs = await SharedPreferences.getInstance();
        final next = [..._history, _Sent(text, DateTime.now())];
        await prefs.setStringList(
            _kHistory, next.map((s) => jsonEncode(s.toJson())).toList());
        if (_accountEmail == null) await prefs.setString(_kGuestEmail, email);
        if (!mounted) return;
        _msgCtrl.clear();
        setState(() => _history = next);
      } else {
        setState(() => _error = (data is Map ? data['error'] as String? : null) ??
            'Couldn\'t send — try again');
      }
    } on FunctionException catch (e) {
      final d = e.details;
      setState(() => _error = (d is Map ? d['error'] as String? : null) ??
          'Couldn\'t send — check your connection');
    } catch (_) {
      setState(() => _error = 'Couldn\'t send — check your connection');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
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
    final accountEmail = _accountEmail;
    final replyTo = accountEmail ?? (_emailCtrl.text.trim().isEmpty ? 'your email' : _emailCtrl.text.trim());

    TextStyle st(double size, Color c, {FontWeight w = FontWeight.w400, double h = 1.35}) =>
        TextStyle(fontFamily: font, fontSize: size, color: c, fontWeight: w, height: h);

    InputDecoration deco(String hint) => InputDecoration(
          hintText: hint,
          hintStyle: st(13, colors.ink3),
          isDense: true,
          filled: true,
          fillColor: colors.surf2,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide(width: 0.5, color: colors.bdr0),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide(width: 0.5, color: colors.bdr0),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(width: 0.5, color: Color(0x660A84FF)),
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Team greeting — left-aligned like an incoming bubble, no background.
        Text('👋 Hi! Write to the TaskEra team — bugs, ideas, anything. '
            'We\'ll reply by email to $replyTo.',
            style: st(12, colors.ink3, h: 1.5)),
        const SizedBox(height: 10),

        // Sent thread (user-only bubbles, right-aligned).
        for (final m in _history) ...[
          Align(
            alignment: Alignment.centerRight,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: Container(
                padding: const EdgeInsets.fromLTRB(11, 8, 11, 8),
                decoration: BoxDecoration(
                  color: const Color(0x120A84FF),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(14), topRight: Radius.circular(14),
                    bottomLeft: Radius.circular(14), bottomRight: Radius.circular(4),
                  ),
                  border: Border.all(width: 0.5, color: const Color(0x330A84FF)),
                ),
                child: Text(m.text, style: st(13, colors.ink)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 3, bottom: 8),
            child: Text('Sent · ${_time(m.at)}', textAlign: TextAlign.right,
                style: st(10, colors.ink3)),
          ),
        ],

        if (accountEmail == null) ...[
          TextField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            style: st(13, colors.ink),
            onChanged: (_) => setState(() {}),
            decoration: deco('Your email (for our reply)'),
          ),
          const SizedBox(height: 8),
        ],

        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: TextField(
              controller: _msgCtrl,
              minLines: 1,
              maxLines: 5,
              maxLength: 4000,
              buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
              textCapitalization: TextCapitalization.sentences,
              style: st(13, colors.ink),
              decoration: deco('Message the team…'),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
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
          ),
        ]),
        if (_error != null) ...[
          const SizedBox(height: 6),
          Text(_error!, style: st(11, const Color(0xFFFF453A))),
        ],
      ]),
    );
  }
}
