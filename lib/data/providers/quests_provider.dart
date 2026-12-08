import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/quests/daily_quests.dart';
import '../repositories/focus_session_repository.dart';
import 'database_provider.dart';
import 'habits_provider.dart';
import 'tasks_provider.dart';

/// Ids of every task linked to any goal.
final _goalTaskIdsProvider = StreamProvider<Set<int>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.select(db.goalTaskLinks).watch().map((l) => {for (final x in l) x.taskId});
});

/// Today's quests as one AsyncValue: loading until every source has a value,
/// error if any source fails.
final dailyQuestsProvider = Provider<AsyncValue<List<Quest>>>((ref) {
  final tasks    = ref.watch(allTasksProvider);
  final habits   = ref.watch(habitsProvider);
  final links    = ref.watch(_goalTaskIdsProvider);
  final sessions = ref.watch(weeklyFocusSessionsProvider);

  for (final v in <AsyncValue<Object>>[tasks, habits, links, sessions]) {
    if (v.hasError) return AsyncError(v.error!, v.stackTrace ?? StackTrace.current);
  }
  if (!tasks.hasValue || !habits.hasValue || !links.hasValue || !sessions.hasValue) {
    return const AsyncLoading();
  }

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final focusSeconds = sessions.value!
      .where((s) => !s.startedAt.isBefore(today))
      .fold<int>(0, (sum, s) => sum + s.durationSeconds);

  return AsyncData(buildDailyQuests(
    now: now,
    tasks: tasks.value!,
    habits: habits.value!,
    goalTaskIds: links.value!,
    focusSecondsToday: focusSeconds,
  ));
});
