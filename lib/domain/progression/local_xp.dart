import '../../data/database.dart';
import 'habit_categories.dart';

/// On-device XP for people who use TaskEra without an account (local
/// storage). Mirrors the server rules in migration 011 (`xp_rules`) and the
/// skill split in 013, so a user who later signs in sees the same kind of
/// numbers. Signed-in users always use the server total instead.
///
/// ponytail: rules duplicated from SQL; if `xp_rules` changes, change
/// [_taskXp]/[_caps] too (or fetch the rules table when online).

const _taskXp = {0: 5, 1: 10, 2: 15, 3: 5, 4: 2};
const _caps = {'task_done': 200, 'habit_checkin': 150, 'focus': 240};
const _goalXp = 100, _focusPerSessionMax = 60;

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// XP per skill (keys as in `kSkills`). Daily caps apply per event per local
/// day, in time order — the same "first come, first paid" as the server.
Map<String, int> computeLocalSkillXp({
  required List<Task> tasks,
  required List<HabitLog> habitLogs,
  required List<FocusSession> focusSessions,
  required List<Goal> goals,
  Map<int, String?> habitCategories = const {},
}) {
  final skills = <String, int>{};
  final used = <(String, DateTime), int>{};

  void award(String event, String skill, DateTime at, int points) {
    final key = (event, _day(at));
    final cap = _caps[event];
    final already = used[key] ?? 0;
    final pay = cap == null ? points : (cap - already).clamp(0, points);
    if (pay <= 0) return;
    used[key] = already + pay;
    skills[skill] = (skills[skill] ?? 0) + pay;
  }

  final done = tasks.where((t) => t.isDone && t.doneAt != null).toList()
    ..sort((a, b) => a.doneAt!.compareTo(b.doneAt!));
  for (final t in done) {
    award('task_done', t.quadrant == 2 ? 'planning' : 'execution', t.doneAt!,
        _taskXp[t.quadrant] ?? 5);
  }

  final logs = habitLogs.where((l) => !l.isSkipped).toList()
    ..sort((a, b) => a.logDate.compareTo(b.logDate));
  for (final l in logs) {
    award('habit_checkin', 'consistency', l.logDate, habitCategory(habitCategories[l.habitId]).xp);
  }

  final sessions = [...focusSessions]..sort((a, b) => a.startedAt.compareTo(b.startedAt));
  for (final s in sessions) {
    final minutes = (s.durationSeconds ~/ 60).clamp(0, _focusPerSessionMax);
    if (minutes > 0) award('focus', 'focus', s.startedAt, minutes);
  }

  final finished = goals.where((g) => g.progressPct >= 1.0).length;
  if (finished > 0) skills['achievement'] = finished * _goalXp;
  return skills;
}
