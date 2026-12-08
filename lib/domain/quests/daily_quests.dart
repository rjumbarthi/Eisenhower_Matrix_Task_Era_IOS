import '../../data/database.dart';

/// Daily Quests (Phase 3). Built on-device from the user's own data, so they
/// work offline. Quests pay no extra XP: each one shows what its action already
/// earns from the server XP rules (migration 011), mirrored in [kXpPerAction].
enum QuestKind { q2Task, habit, focus, goalTask }

/// Mirrors the seed values of `public.xp_rules` (011_xp_engine.sql).
/// ponytail: static copy; read `xp_rules` if rules start changing server-side.
const kXpPerAction = <String, int>{
  'task_done_q0': 5, 'task_done_q1': 10, 'task_done_q2': 15,
  'task_done_q3': 5, 'task_done_q4': 2, 'habit_checkin': 10, 'focus_minute': 1,
};

const kFocusQuestMinutes = 25;

class Quest {
  final QuestKind kind;
  final String subject; // task title / "emoji name" / '' for focus
  final int minutes;    // estimated duration
  final int xp;
  final double progress; // 0..1
  final int? taskId;
  final int? habitId;
  final int? quadrant;   // tasks only, for the card tint
  final int? habitColor; // ARGB, habits only

  const Quest({
    required this.kind, required this.subject, required this.minutes,
    required this.xp, required this.progress,
    this.taskId, this.habitId, this.quadrant, this.habitColor,
  });

  bool get done => progress >= 1;
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

int _taskXp(Task t) => kXpPerAction['task_done_q${t.quadrant}'] ?? 0;

/// Today's quests, in display order. Deterministic for the same inputs, and
/// stable through the day: a task completed today stays a candidate, and
/// candidates are ordered by fields completion doesn't change, so finishing
/// a quest marks it done instead of swapping in a new one.
List<Quest> buildDailyQuests({
  required DateTime now,
  required List<Task> tasks,          // active + done
  required List<Habit> habits,
  required Set<int> goalTaskIds,      // tasks linked to any goal
  required int focusSecondsToday,
}) {
  final eligible = tasks
      .where((t) => !t.isDone || (t.doneAt != null && _sameDay(t.doneAt!, now)))
      .toList()
    ..sort((a, b) {
      final da = a.dueDate, db = b.dueDate;
      if (da != db) {
        if (da == null) return 1;
        if (db == null) return -1;
        return da.compareTo(db);
      }
      final s = a.sortOrder.compareTo(b.sortOrder);
      return s != 0 ? s : a.id.compareTo(b.id);
    });

  Quest taskQuest(QuestKind kind, Task t) => Quest(
        kind: kind, subject: t.title, minutes: t.timeAllocatedMin ?? kFocusQuestMinutes,
        xp: _taskXp(t), progress: t.isDone ? 1 : 0, taskId: t.id, quadrant: t.quadrant);

  final quests = <Quest>[];

  final q2 = eligible.where((t) => t.quadrant == 2).firstOrNull;
  if (q2 != null) quests.add(taskQuest(QuestKind.q2Task, q2));

  final sortedHabits = [...habits]..sort((a, b) {
      final sa = a.scheduledTime, sb = b.scheduledTime;
      if (sa != sb) {
        if (sa == null) return 1;
        if (sb == null) return -1;
        return sa.compareTo(sb);
      }
      return a.id.compareTo(b.id);
    });
  final h = sortedHabits.firstOrNull;
  if (h != null) {
    final checked = h.lastCheckedDate != null && _sameDay(h.lastCheckedDate!, now);
    quests.add(Quest(
      kind: QuestKind.habit, subject: '${h.emoji} ${h.name}'.trim(),
      minutes: h.durationMinutes ?? 5, xp: kXpPerAction['habit_checkin']!,
      progress: checked ? 1 : 0, habitId: h.id, habitColor: h.accentColorValue));
  }

  // Focus only once there is something to focus on.
  if (quests.isNotEmpty || eligible.isNotEmpty) {
    quests.add(Quest(
      kind: QuestKind.focus, subject: '', minutes: kFocusQuestMinutes,
      xp: kXpPerAction['focus_minute']! * kFocusQuestMinutes,
      progress: (focusSecondsToday / (kFocusQuestMinutes * 60)).clamp(0.0, 1.0)));
  }

  final goalTask = eligible
      .where((t) => goalTaskIds.contains(t.id) && t.id != q2?.id)
      .firstOrNull;
  if (goalTask != null) quests.add(taskQuest(QuestKind.goalTask, goalTask));

  return quests;
}
