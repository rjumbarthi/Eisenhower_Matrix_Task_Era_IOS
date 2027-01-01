import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/database.dart';
import '../../data/providers/database_provider.dart';
import '../../l10n/app_l10n.dart';
import '../../routing/routes.dart';
import '../../services/notification_service.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/celebration.dart';
import '../../widgets/wallpaper_background.dart';

/// Asked once, on a new user's first visit to Tasks: one real task, shown
/// straight back as "Do this task now", then a celebration.
class FirstTaskScreen extends ConsumerStatefulWidget {
  const FirstTaskScreen({super.key});

  @override
  ConsumerState<FirstTaskScreen> createState() => _FirstTaskScreenState();
}

class _FirstTaskScreenState extends ConsumerState<FirstTaskScreen> {
  final _text = TextEditingController();
  String? _added;
  bool _saving = false;
  bool _celebrating = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final title = _text.text.trim();
    if (title.isEmpty || _saving) return;
    _saving = true;
    // Quadrant 1, so it is the task "Do this now" picks.
    await ref.read(appDatabaseProvider).tasksDao.insertTask(
        TasksCompanion(title: Value(title), quadrant: const Value(1)));
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _added = title);
  }

  // Every way off this screen. Now they have seen what a reminder would be
  // for, ask about notifications.
  void _leave() {
    context.go(KaalRoutes.tasks);
    unawaited(NotificationService.instance.requestPermission());
  }

  void _done() {
    // No animation for people who have turned motion off.
    if (MediaQuery.disableAnimationsOf(context)) {
      _leave();
    } else {
      setState(() => _celebrating = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = KaalTheme.of(context);
    final colors = theme.colors;
    final l = AppL10n.of(context);
    TextStyle style(double size, Color color, [double weight = 400]) => TextStyle(
        fontFamily: theme.fontFamily, fontSize: size, color: color, height: 1.25,
        fontVariations: [FontVariation('wght', weight)]);
    final added = _added;

    Widget button(String label, VoidCallback onTap) => Semantics(button: true, child: GestureDetector(
          onTap: onTap,
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(color: KaalColors.acc, borderRadius: BorderRadius.circular(12)),
            child: Text(label, style: style(15, Colors.white, 700)),
          ),
        ));

    return Stack(
      children: [
        const Positioned.fill(child: WallpaperBackground()),
        Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Spacer(),
                  if (added == null) ...[
                    Text(context.tr('What do you need to do next?'), style: style(24, colors.ink, 700)),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _text,
                      autofocus: true,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _add(),
                      style: style(17, colors.ink),
                      decoration: InputDecoration(
                        hintText: context.tr('Write one task'),
                        hintStyle: style(17, colors.ink3),
                        filled: true,
                        fillColor: colors.surf2,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                    ),
                  ] else
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: KaalColors.q1.withValues(alpha: 0.07),
                        border: Border.all(color: KaalColors.q1.withValues(alpha: 0.6)),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.doThisNow, style: style(12, colors.textOrPlain(KaalColors.q1), 700)),
                          const SizedBox(height: 8),
                          Text(added, style: style(24, colors.ink, 700)),
                        ],
                      ),
                    ),
                  const Spacer(),
                  if (added == null) ...[
                    button(context.tr('Add task'), _add),
                    Semantics(button: true, child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _leave,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Text(l.skip, textAlign: TextAlign.center, style: style(13, colors.ink3)),
                      ),
                    )),
                  ] else
                    button(l.continueLabel, _done),
                ],
              ),
            ),
          ),
        ),
        if (_celebrating)
          Positioned.fill(child: Celebration(onDone: () {
            if (mounted) _leave();
          })),
      ],
    );
  }
}
