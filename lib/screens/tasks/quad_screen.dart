import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:drift/drift.dart' show Value;

import '../../data/database.dart' show Task, TasksCompanion;
import '../../data/providers/database_provider.dart';
import '../../data/providers/tasks_provider.dart';
import '../../settings/kaal_settings.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/kaal_sheet.dart';
import '../../widgets/quad_names.dart';
import '../../widgets/add_back_button.dart';
import '../../l10n/app_l10n.dart';
import '../focus/focus_session_modal.dart';
import '../../l10n/now.dart';

// Floating "✓ task done" toast with Undo. Force-closes after ~2s so it never
// lingers if a rebuild/disposal interferes with the SnackBar's own timer.
void _showTaskDoneSnack(BuildContext context, WidgetRef ref, int taskId, String title) {
  final navBottom = MediaQuery.viewPaddingOf(context).bottom + 64 + 8;
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  final controller = messenger.showSnackBar(SnackBar(
    content: Text('✓  $title',
        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: Colors.white),
        overflow: TextOverflow.ellipsis),
    backgroundColor: const Color(0xFF1C1C1E),
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    margin: EdgeInsets.fromLTRB(12, 0, 12, navBottom),
    duration: const Duration(milliseconds: 2000),
    action: SnackBarAction(
      label: context.tr('Undo'),
      // Fixed-dark snackbar — never colors.textOrPlain here.
      textColor: KaalTheme.of(context).colors.plainText ? Colors.white : KaalColors.acc2,
      onPressed: () => ref.read(appDatabaseProvider).tasksDao.toggleDone(taskId, false),
    ),
  ));
  Timer(const Duration(milliseconds: 2100), () {
    try { controller.close(); } catch (_) {}
  });
}

// ── Helpers ───────────────────────────────────────────────────────────────────

int _quadInt(String q) => switch (q) { 'q1' => 1, 'q2' => 2, 'q3' => 3, _ => 4 };

Color _quadColor(String q) => switch (q) {
      'q1' => KaalColors.q1,
      'q2' => KaalColors.q2,
      'q3' => KaalColors.q3,
      _ => KaalColors.q4,
    };

// ── Screen ────────────────────────────────────────────────────────────────────

class QuadScreen extends ConsumerWidget {
  final String quad; // 'q1'|'q2'|'q3'|'q4'
  const QuadScreen({super.key, required this.quad});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = KaalTheme.of(context).colors;
    final qi = _quadInt(quad);
    final color = _quadColor(quad);
    final label = context.quadLabel(qi);

    final tasks = ref.watch(quadrantTasksProvider(qi)).valueOrNull ?? [];

    // Featured task: highest urgency score, else first
    final featured = tasks.isEmpty
        ? null
        : tasks.reduce((a, b) => (a.urgencyScore ?? 0) >= (b.urgencyScore ?? 0) ? a : b);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(12, 8, 12, 16 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Sub-bar
          Row(
            children: [
              AddBackButton(onTap: () => context.pop()),
              SizedBox(width: 8),
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontFamily: KaalTheme.of(context).fontFamily,
                        fontVariations: [FontVariation('wght', 600)],
                        fontSize: 19,
                        letterSpacing: -0.5,
                        color: colors.textOrPlain(color))),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(8, 3, 8, 3),
                decoration: BoxDecoration(
                    color: KaalColors.accBg,
                    borderRadius: BorderRadius.circular(6)),
                child: Text(trNow("✦ TaskEra AI"),
                    style: TextStyle(
                        fontFamily: KaalTheme.of(context).fontFamily,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: colors.textOrPlain(KaalColors.acc2))),
              ),
            ],
          ),
          SizedBox(height: 10),

          if (featured != null) ...[
            _FeaturedCard(task: featured, color: color, colors: colors),
            SizedBox(height: 16),
          ] else ...[
            _EmptyFeaturedCard(color: color, colors: colors),
            SizedBox(height: 16),
          ],

          // Tasks section header
          Text(
            trfNow("{length} TASKS", {'length': tasks.length}),
            style: TextStyle(
                fontFamily: KaalTheme.of(context).fontFamily,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                color: colors.ink3),
          ),
          SizedBox(height: 6),

          for (final task in tasks) ...[
            _QuadTaskRow(task: task, qColor: color, colors: colors),
            SizedBox(height: 4),
          ],

          if (tasks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(context.tr('No tasks yet'),
                    style: TextStyle(
                        fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink3)),
              ),
            ),

          SizedBox(height: 4),
          // Add task row
          Semantics(button: true, child: GestureDetector(
            onTap: () => context.push('/tasks/edittask?quad=$qi'),
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
              decoration: BoxDecoration(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(width: 0.5, color: color.withAlpha(0x60)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add, size: 14, color: color),
                  SizedBox(width: 6),
                  Text(context.tr('Add task'),
                      style: TextStyle(
                          fontFamily: KaalTheme.of(context).fontFamily,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colors.textOrPlain(color))),
                ],
              ),
            ),
          )),
        ],
      ),
    );
  }
}

// ── Featured AI card ──────────────────────────────────────────────────────────

class _FeaturedCard extends StatelessWidget {
  final Task task;
  final Color color;
  final KaalColors colors;
  const _FeaturedCard(
      {required this.task, required this.color, required this.colors});

  @override
  Widget build(BuildContext context) {
    final hasScore = task.urgencyScore != null;
    final score = task.urgencyScore ?? 0;
    final scoreStr = score.toStringAsFixed(1);
    final qLabel = context.quadLabel(task.quadrant.clamp(1, 4));
    final meta = hasScore ? '$qLabel · Score $scoreStr/10' : qLabel;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withAlpha(0x12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(width: 0.5, color: color.withAlpha(0x40)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            trNow("SUGGESTED FOCUS"),
            style: TextStyle(
                fontFamily: KaalTheme.of(context).fontFamily,
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: colors.textOrPlain(KaalColors.acc2)),
          ),
          SizedBox(height: 6),
          Text(
            task.title,
            style: TextStyle(
                fontFamily: KaalTheme.of(context).fontFamily,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: colors.ink,
                height: 1.2),
          ),
          SizedBox(height: 4),
          Text(meta,
              style:
                  TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3)),
          if (hasScore) ...[
            SizedBox(height: 10),
            Row(
              children: [
                Text(context.tr('Priority'),
                    style: TextStyle(
                        fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, color: colors.ink3)),
                const Spacer(),
                Text(scoreStr,
                    style: TextStyle(
                        fontFamily: KaalTheme.of(context).fontFamily,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: colors.textOrPlain(color))),
              ],
            ),
            SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: SizedBox(
                height: 3,
                child: Row(
                  children: [
                    Expanded(
                        flex: (score * 10).round(),
                        child: Container(color: color)),
                    Expanded(
                        flex: (100 - (score * 10).round()).clamp(0, 100),
                        child: Container(color: colors.surf3)),
                  ],
                ),
              ),
            ),
          ],
          SizedBox(height: 12),
          Semantics(button: true, child: GestureDetector(
            onTap: () => showFocusSession(context, taskId: task.id),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(10)),
              alignment: Alignment.center,
              child: Text(context.tr('Start This Task'),
                  style: TextStyle(
                      fontFamily: KaalTheme.of(context).fontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.white)),
            ),
          )),
        ],
      ),
    );
  }
}

class _EmptyFeaturedCard extends StatelessWidget {
  final Color color;
  final KaalColors colors;
  const _EmptyFeaturedCard({required this.color, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withAlpha(0x0C),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(width: 0.5, color: color.withAlpha(0x33)),
      ),
      alignment: Alignment.center,
      child: Text(context.tr('Add your first task to get AI recommendations'),
          textAlign: TextAlign.center,
          style: TextStyle(
              fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink3)),
    );
  }
}

// ── Task row context menu ─────────────────────────────────────────────────────

Future<void> _showQuadTaskMenu(
    BuildContext ctx, WidgetRef ref, Task task, Color qColor, KaalColors colors) async {
  final db = ref.read(appDatabaseProvider);
  await showModalBottomSheet<void>(
    context: ctx,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => KaalSheetSurface(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _QMenuItem(icon: Icons.edit_outlined, label: trNow("Edit"), color: colors.ink,
              onTap: () { Navigator.pop(sheetCtx); ctx.push('/tasks/taskdetail/${task.id}'); }),
          _QMenuItem(
              icon: task.isDone ? Icons.radio_button_unchecked : Icons.check_circle_outline,
              label: task.isDone ? trNow("Mark undone") : trNow("Mark done"),
              color: colors.textOrPlain(const Color(0xFF30D158)),
              onTap: () { Navigator.pop(sheetCtx); db.tasksDao.toggleDone(task.id, !task.isDone); }),
          _QMenuItem(icon: Icons.copy_outlined, label: trNow("Duplicate"), color: colors.ink,
              onTap: () { Navigator.pop(sheetCtx); db.tasksDao.duplicateTask(task.id); }),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Row(
              children: [
                Text(trNow("Move to "), style: TextStyle(fontFamily: KaalTheme.of(ctx).fontFamily, fontSize: 13, color: colors.ink3)),
                for (final q in [1, 2, 3, 4])
                  if (q != task.quadrant)
                    Semantics(button: true, child: GestureDetector(
                      onTap: () { Navigator.pop(sheetCtx); db.tasksDao.updateTask(task.id, TasksCompanion(quadrant: Value(q))); },
                      child: Container(
                        margin: const EdgeInsets.only(left: 6),
                        padding: const EdgeInsets.fromLTRB(8, 3, 8, 3),
                        decoration: BoxDecoration(
                          color: qColor.withAlpha(0x1A),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(width: 0.5, color: qColor.withAlpha(0x40)),
                        ),
                        child: Text('Q$q', style: TextStyle(fontFamily: KaalTheme.of(ctx).fontFamily, fontSize: 13, fontWeight: FontWeight.w600, color: colors.ink)),
                      ),
                    )),
              ],
            ),
          ),
          const SizedBox(height: 4),
          _QMenuItem(icon: Icons.delete_outline, label: trNow("Delete"), color: colors.textOrPlain(KaalColors.warn),
              onTap: () { Navigator.pop(sheetCtx); db.tasksDao.deleteTask(task.id); }),
        ],
      ),
    ),
  );
}

class _QMenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _QMenuItem({required this.icon, required this.label, required this.color, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return Semantics(button: true, child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        child: Row(children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Text(label, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15, color: color)),
        ]),
      ),
    ));
  }
}

// ── Task row ──────────────────────────────────────────────────────────────────

class _QuadTaskRow extends ConsumerWidget {
  final Task task;
  final Color qColor;
  final KaalColors colors;
  const _QuadTaskRow(
      {required this.task, required this.qColor, required this.colors});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Semantics(button: true, child: GestureDetector(
      onTap: () => context.push('/tasks/taskdetail/${task.id}'),
      onLongPress: () => _showQuadTaskMenu(context, ref, task, qColor, colors),
      onSecondaryTap: () => _showQuadTaskMenu(context, ref, task, qColor, colors),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(width: 0.5, color: colors.bdr),
        ),
        child: Row(
          textDirection: ref.watch(kaalSettingsProvider.select((s) => s.sw('leftHanded')))
              ? TextDirection.rtl : TextDirection.ltr,
          children: [
            Expanded(
                child: Text(task.title,
                    style: TextStyle(
                        fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink))),
            if (task.dueLabel != null) ...[
              SizedBox(width: 6),
              Text(task.dueLabel!,
                  style: TextStyle(
                      fontFamily: KaalTheme.of(context).fontFamily,
                      fontSize: 11,
                      color: task.isOverdue ? colors.textOrPlain(KaalColors.warn) : colors.ink3)),
            ],
            SizedBox(width: 8),
            Semantics(button: true, label: trNow('Done'), child: GestureDetector(
              onTap: () {
                final nowDone = !task.isDone;
                ref.read(appDatabaseProvider).tasksDao.toggleDone(task.id, nowDone);
                if (nowDone) _showTaskDoneSnack(context, ref, task.id, task.title);
              },
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: task.isDone ? qColor : qColor.withAlpha(0x1A),
                  shape: BoxShape.circle,
                  border: Border.all(width: 0.5, color: qColor.withAlpha(0x99)),
                ),
                child: Center(
                  child: Icon(Icons.check_rounded, size: 14,
                      color: task.isDone ? Colors.white : qColor.withAlpha(0x80)),
                ),
              ),
            )),
          ],
        ),
      ),
    ));
  }
}
