import 'dart:async';

import 'package:drift/drift.dart';

import 'habit_math.dart';
import '../services/analytics_service.dart';
import '../services/coins_service.dart';
import '../services/review_prompt_service.dart';
import 'db_connection.dart';
import 'sync_store.dart';
import 'tables/tasks_table.dart';
import 'tables/habits_table.dart';
import 'tables/goals_table.dart';
import 'tables/notes_table.dart';
import 'tables/calendar_table.dart';
import 'tables/lists_table.dart';
import 'tables/focus_sessions_table.dart';
import 'tables/databases_table.dart';

export 'tables/tasks_table.dart';
export 'tables/habits_table.dart';
export 'tables/goals_table.dart';
export 'tables/notes_table.dart';
export 'tables/calendar_table.dart';
export 'tables/lists_table.dart';
export 'tables/focus_sessions_table.dart';
export 'tables/databases_table.dart';

part 'database.g.dart';

// ── DAOs ──────────────────────────────────────────────────────────────────────

@DriftAccessor(tables: [Tasks, Subtasks])
class TasksDao extends DatabaseAccessor<AppDatabase> with _$TasksDaoMixin {
  TasksDao(super.db);

  Stream<List<Task>> watchByQuadrant(int quadrant) => (select(tasks)
        ..where((t) => t.quadrant.equals(quadrant) & t.isDone.equals(false))
        ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
      .watch();

  Stream<List<Task>> watchInbox() => (select(tasks)
        ..where((t) => t.quadrant.equals(0) & t.isDone.equals(false))
        ..orderBy([(t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc)]))
      .watch();

  Stream<List<Task>> watchDone() => (select(tasks)
        ..where((t) => t.isDone.equals(true))
        ..orderBy([
          (t) => OrderingTerm(
              expression: t.doneAt, mode: OrderingMode.desc)
        ]))
      .watch();

  Stream<List<Task>> watchAll() =>
      (select(tasks)..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
          .watch();

  Stream<List<Subtask>> watchSubtasks(int taskId) => (select(subtasks)
        ..where((s) => s.taskId.equals(taskId))
        ..orderBy([(s) => OrderingTerm(expression: s.sortOrder)]))
      .watch();

  // Seed rows are inserted before AnalyticsService.init, so they aren't counted.
  Future<int> insertTask(TasksCompanion entry) {
    AnalyticsService.instance.capture('task_created');
    return into(tasks).insert(entry);
  }

  Future<int> insertSubtask(SubtasksCompanion entry) =>
      into(subtasks).insert(entry);

  Future<void> toggleDone(int id, bool done) async {
    await (update(tasks)..where((t) => t.id.equals(id))).write(TasksCompanion(
      isDone: Value(done),
      doneAt: Value(done ? DateTime.now() : null),
    ));
    await db.recomputeGoalForTask(id);
    if (done) {
      unawaited(ReviewPromptService.onTaskCompleted());
      final task = await getTask(id);
      if (task != null) {
        unawaited(CoinsService.instance.award(
          CoinsService.taskCoins[task.quadrant] ?? 1,
          reason: 'task_q${task.quadrant}',
        ));
      }
    }
  }

  Future<void> toggleSubtaskDone(int id, bool done) =>
      (update(subtasks)..where((s) => s.id.equals(id)))
          .write(SubtasksCompanion(isDone: Value(done)));

  Stream<Task?> watchTask(int id) =>
      (select(tasks)..where((t) => t.id.equals(id))).watchSingleOrNull();

  Future<Task?> getTask(int id) =>
      (select(tasks)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<void> updateTask(int id, TasksCompanion companion) =>
      (update(tasks)..where((t) => t.id.equals(id))).write(companion);

  Future<void> deleteTask(int id) =>
      (delete(tasks)..where((t) => t.id.equals(id))).go();

  Future<int> duplicateTask(int id) async {
    final t = await getTask(id);
    if (t == null) return -1;
    return insertTask(TasksCompanion(
      title: Value(t.title), quadrant: Value(t.quadrant),
      notes: Value(t.notes), dueDate: Value(t.dueDate),
    ));
  }

  // Accumulate focus time onto a task (called when a focus session is logged).
  Future<void> addFocusSeconds(int taskId, int seconds) async {
    final t = await getTask(taskId);
    if (t == null) return;
    await (update(tasks)..where((x) => x.id.equals(taskId))).write(
      TasksCompanion(totalFocusSeconds: Value(t.totalFocusSeconds + seconds)),
    );
  }
}

@DriftAccessor(tables: [FocusSessions])
class FocusDao extends DatabaseAccessor<AppDatabase> with _$FocusDaoMixin {
  FocusDao(super.db);

  Future<int> insertSession(FocusSessionsCompanion entry) =>
      into(focusSessions).insert(entry);

  // Sessions started within [from, to) — newest first.
  Stream<List<FocusSession>> watchSessionsInRange(DateTime from, DateTime to) =>
      (select(focusSessions)
            ..where((s) =>
                s.startedAt.isBiggerOrEqualValue(from) &
                s.startedAt.isSmallerThanValue(to))
            ..orderBy([(s) => OrderingTerm(expression: s.startedAt, mode: OrderingMode.desc)]))
          .watch();
}

@DriftAccessor(tables: [Habits, SubHabits, HabitLogs])
class HabitsDao extends DatabaseAccessor<AppDatabase> with _$HabitsDaoMixin {
  HabitsDao(super.db);

  Stream<List<Habit>> watchAll() =>
      (select(habits)..orderBy([(h) => OrderingTerm(expression: h.id)]))
          .watch();

  Stream<List<SubHabit>> watchSubHabits(int habitId) => (select(subHabits)
        ..where((s) => s.habitId.equals(habitId))
        ..orderBy([(s) => OrderingTerm(expression: s.sortOrder)]))
      .watch();

  Future<int> insertHabit(HabitsCompanion entry) {
    AnalyticsService.instance.capture('habit_created');
    return into(habits).insert(entry);
  }

  Future<int> insertSubHabit(SubHabitsCompanion entry) =>
      into(subHabits).insert(entry);

  Future<void> toggleSubHabitDone(int id, bool done) =>
      (update(subHabits)..where((s) => s.id.equals(id)))
          .write(SubHabitsCompanion(isDone: Value(done)));

  // One-shot read of a habit's sub-habits (ordered) — used by the edit screen.
  Future<List<SubHabit>> getSubHabits(int habitId) => (select(subHabits)
        ..where((s) => s.habitId.equals(habitId))
        ..orderBy([(s) => OrderingTerm(expression: s.sortOrder)]))
      .get();

  Future<void> deleteSubHabit(int id) =>
      (delete(subHabits)..where((s) => s.id.equals(id))).go();

  Future<void> deleteSubHabitsForHabit(int habitId) =>
      (delete(subHabits)..where((s) => s.habitId.equals(habitId))).go();

  Stream<Habit?> watchHabit(int id) => watchAllWithWeeklyFill()
      .map((rows) => rows.where((h) => h.id == id).firstOrNull);

  /// Every habit's log, by habit and day.
  static Map<int, HabitDays> daysByHabit(List<HabitLog> logs) {
    final out = <int, HabitDays>{};
    for (final l in logs) {
      final day = dayOf(l.logDate);
      final days = out[l.habitId] ??= {};
      days[day] = (days[day] ?? false) || !l.isSkipped; // done wins
    }
    return out;
  }

  // Habits with their streak, 7-day count and last check-in worked out from the
  // log. The stored columns only change on a check-in on this device, so they
  // never fall after missed days and miss check-ins synced from elsewhere.
  Stream<List<Habit>> watchAllWithWeeklyFill() {
    final controller = StreamController<List<Habit>>.broadcast();
    List<Habit>? latestHabits;
    Map<int, HabitDays>? latestLogs;
    Timer? midnight;

    void emit() {
      final rows = latestHabits;
      final logs = latestLogs;
      if (rows == null || logs == null || controller.isClosed) return;
      final now = DateTime.now();
      final today = dayOf(now);
      final weekAgo = DateTime(now.year, now.month, now.day - 6);
      midnight?.cancel();
      midnight = Timer(
          DateTime(now.year, now.month, now.day + 1).difference(now) + const Duration(seconds: 1), emit);
      controller.add([
        for (final h in rows) () {
          final log = logs[h.id] ?? const <DateTime, bool>{};
          final streak = habitStreak(log, h.frequencyLabel, now);
          final done = [for (final e in log.entries) if (e.value && !e.key.isAfter(today)) e.key];
          return h.copyWith(
            streakLabel: streak > 0 ? '🔥 ${streak}d' : '',
            weeklyFilledCount: done.where((d) => !d.isBefore(weekAgo)).length,
            lastCheckedDate: Value(done.isEmpty ? null : done.reduce((a, b) => a.isAfter(b) ? a : b)),
          );
        }(),
      ]);
    }

    final habitsSub = watchAll().listen((rows) { latestHabits = rows; emit(); });
    final logsSub = select(habitLogs).watch().listen((rows) { latestLogs = daysByHabit(rows); emit(); });

    controller.onCancel = () {
      midnight?.cancel();
      habitsSub.cancel();
      logsSub.cancel();
    };
    return controller.stream;
  }

  Future<Habit?> getHabit(int id) =>
      (select(habits)..where((h) => h.id.equals(id))).getSingleOrNull();

  Future<void> updateHabit(int id, HabitsCompanion companion) =>
      (update(habits)..where((h) => h.id.equals(id))).write(companion);

  Future<void> _saveStreak(int id) async {
    final habit = await getHabit(id);
    if (habit == null) return;
    final logs = await (select(habitLogs)..where((l) => l.habitId.equals(id))).get();
    final n = habitStreak(daysByHabit(logs)[id] ?? const {}, habit.frequencyLabel, DateTime.now());
    final label = n > 0 ? '🔥 ${n}d' : '';
    await (update(habits)..where((h) => h.id.equals(id)))
        .write(HabitsCompanion(streakLabel: Value(label)));
  }

  // [on]: an earlier day, for a widget check-in applied after midnight.
  Future<void> toggleCheckedToday(int id, bool check, int newCount, {DateTime? on}) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dateOnly = on ?? today;
    await transaction(() async {
      if (dateOnly == today) {
        await (update(habits)..where((h) => h.id.equals(id))).write(HabitsCompanion(
          weeklyFilledCount: Value(newCount),
          lastCheckedDate: Value(check ? now : null),
        ));
      }
      if (check) {
        // Upsert on (habit_id, log_date); if a skip log exists for today, flip
        // it back to a completion (is_skipped = false).
        await into(habitLogs).insert(
          HabitLogsCompanion(habitId: Value(id), logDate: Value(dateOnly)),
          onConflict: DoUpdate(
            (_) => const HabitLogsCompanion(isSkipped: Value(false)),
            target: [habitLogs.habitId, habitLogs.logDate],
          ),
        );
      } else {
        await (delete(habitLogs)
              ..where((l) => l.habitId.equals(id) & l.logDate.equals(dateOnly)))
            .go();
      }
    });
    await _saveStreak(id);
    if (check) {
      unawaited(ReviewPromptService.onHabitChecked());
      unawaited(CoinsService.instance.award(1, reason: 'habit'));
    }
  }

  // All non-skipped log entries across ALL habits for a given date range [start, end).
  Stream<List<HabitLog>> watchWeekLogs(DateTime start, DateTime end) {
    return (select(habitLogs)
          ..where((l) =>
              l.logDate.isBiggerOrEqualValue(start) &
              l.logDate.isSmallerThanValue(end) &
              l.isSkipped.equals(false)))
        .watch();
  }

  // All log entries for a given habit in the given calendar month.
  Stream<List<HabitLog>> watchMonthLogs(int habitId, int year, int month) {
    final start = DateTime(year, month, 1);
    final end   = DateTime(year, month + 1, 1);
    return (select(habitLogs)
          ..where((l) =>
              l.habitId.equals(habitId) &
              l.logDate.isBiggerOrEqualValue(start) &
              l.logDate.isSmallerThanValue(end)))
        .watch();
  }

  Future<void> skipToday(int habitId) async {
    final now = DateTime.now();
    final dateOnly = DateTime(now.year, now.month, now.day);
    // Upsert on the (habit_id, log_date) unique key — NOT the primary key — so an
    // existing log for today (e.g. a check) is flipped to skipped instead of
    // hitting a UNIQUE constraint failure.
    await into(habitLogs).insert(
      HabitLogsCompanion(
        habitId: Value(habitId),
        logDate: Value(dateOnly),
        isSkipped: const Value(true),
      ),
      onConflict: DoUpdate(
        (_) => const HabitLogsCompanion(isSkipped: Value(true)),
        target: [habitLogs.habitId, habitLogs.logDate],
      ),
    );
    await _saveStreak(habitId);
  }

  Stream<List<HabitLog>> watchHabitAllLogs(int habitId) =>
      (select(habitLogs)
            ..where((l) => l.habitId.equals(habitId))
            ..orderBy([(l) => OrderingTerm(expression: l.logDate)]))
          .watch();

  Stream<List<HabitLog>> watchAllLogsInRange(DateTime from, DateTime to) =>
      (select(habitLogs)
            ..where((l) =>
                l.logDate.isBiggerOrEqualValue(from) &
                l.logDate.isSmallerThanValue(to))
            ..orderBy([(l) => OrderingTerm(expression: l.logDate)]))
          .watch();

  Future<void> deleteHabit(int id) =>
      (delete(habits)..where((h) => h.id.equals(id))).go();
}

@DriftAccessor(tables: [Goals, GoalTaskLinks, GoalHabitLinks])
class GoalsDao extends DatabaseAccessor<AppDatabase> with _$GoalsDaoMixin {
  GoalsDao(super.db);

  Stream<List<Goal>> watchAll() =>
      (select(goals)..orderBy([(g) => OrderingTerm(expression: g.id)]))
          .watch();

  Future<List<GoalTaskLink>> getTaskLinks(int goalId) =>
      (select(goalTaskLinks)..where((l) => l.goalId.equals(goalId))).get();

  Future<List<GoalHabitLink>> getHabitLinks(int goalId) =>
      (select(goalHabitLinks)..where((l) => l.goalId.equals(goalId))).get();

  Stream<Goal?> watchGoal(int id) =>
      (select(goals)..where((g) => g.id.equals(id))).watchSingleOrNull();

  Future<Goal?> getGoal(int id) =>
      (select(goals)..where((g) => g.id.equals(id))).getSingleOrNull();

  Future<void> updateGoal(int id, GoalsCompanion companion) =>
      (update(goals)..where((g) => g.id.equals(id))).write(companion);

  Future<int> insertGoal(GoalsCompanion entry) => into(goals).insert(entry);

  Future<void> insertTaskLink(GoalTaskLinksCompanion entry) =>
      into(goalTaskLinks).insert(entry);

  Future<void> insertHabitLink(GoalHabitLinksCompanion entry) =>
      into(goalHabitLinks).insert(entry);

  Stream<List<GoalTaskLink>> watchTaskLinks(int goalId) =>
      (select(goalTaskLinks)..where((l) => l.goalId.equals(goalId))).watch();

  Future<void> linkTask(int goalId, int taskId) async {
    await into(goalTaskLinks).insertOnConflictUpdate(
      GoalTaskLinksCompanion(goalId: Value(goalId), taskId: Value(taskId)),
    );
    await db.recomputeGoalProgress(goalId);
  }

  Future<void> unlinkTask(int goalId, int taskId) async {
    await (delete(goalTaskLinks)
          ..where((l) => l.goalId.equals(goalId) & l.taskId.equals(taskId)))
        .go();
    await db.recomputeGoalProgress(goalId);
  }

  Stream<List<GoalHabitLink>> watchHabitLinks(int goalId) =>
      (select(goalHabitLinks)..where((l) => l.goalId.equals(goalId))).watch();

  Future<void> linkHabit(int goalId, int habitId) =>
      into(goalHabitLinks).insertOnConflictUpdate(
        GoalHabitLinksCompanion(goalId: Value(goalId), habitId: Value(habitId)),
      );

  Future<void> unlinkHabit(int goalId, int habitId) =>
      (delete(goalHabitLinks)
            ..where((l) => l.goalId.equals(goalId) & l.habitId.equals(habitId)))
          .go();

  Future<void> deleteGoal(int id) =>
      (delete(goals)..where((g) => g.id.equals(id))).go();
}

@DriftAccessor(tables: [Notes, NoteTags, NoteTaskLinks])
class NotesDao extends DatabaseAccessor<AppDatabase> with _$NotesDaoMixin {
  NotesDao(super.db);

  Stream<List<Note>> watchAll() => (select(notes)
        ..orderBy([
          (n) =>
              OrderingTerm(expression: n.isPinned, mode: OrderingMode.desc),
          (n) => OrderingTerm(expression: n.updatedAt, mode: OrderingMode.desc),
        ]))
      .watch();

  Stream<List<NoteTag>> watchTags(int noteId) => (select(noteTags)
        ..where((t) => t.noteId.equals(noteId))
        ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
      .watch();

  Future<List<NoteTag>> getTagsOnce(int noteId) =>
      (select(noteTags)..where((t) => t.noteId.equals(noteId))
        ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
          .get();

  Future<Note?> getNote(int id) =>
      (select(notes)..where((n) => n.id.equals(id))).getSingleOrNull();

  Future<int> insertNote(NotesCompanion entry) => into(notes).insert(entry);

  Future<void> updateNote(int id, NotesCompanion companion) =>
      (update(notes)..where((n) => n.id.equals(id))).write(companion);

  Future<int> insertTag(NoteTagsCompanion entry) =>
      into(noteTags).insert(entry);

  Future<void> deleteNote(int id) =>
      (delete(notes)..where((n) => n.id.equals(id))).go();

  // ── Linked tasks ──────────────────────────────────────────────────────────

  Stream<List<NoteTaskLink>> watchTaskLinks(int noteId) =>
      (select(noteTaskLinks)..where((l) => l.noteId.equals(noteId))).watch();

  Future<List<NoteTaskLink>> getTaskLinks(int noteId) =>
      (select(noteTaskLinks)..where((l) => l.noteId.equals(noteId))).get();

  Future<void> linkTask(int noteId, int taskId) =>
      into(noteTaskLinks).insertOnConflictUpdate(
        NoteTaskLinksCompanion(noteId: Value(noteId), taskId: Value(taskId)),
      );

  Future<void> unlinkTask(int noteId, int taskId) =>
      (delete(noteTaskLinks)
            ..where((l) => l.noteId.equals(noteId) & l.taskId.equals(taskId)))
          .go();

  /// Replaces a note's linked-task set in one pass (used on save).
  Future<void> setTaskLinks(int noteId, Set<int> taskIds) async {
    final current = (await getTaskLinks(noteId)).map((l) => l.taskId).toSet();
    for (final id in taskIds.difference(current)) { await linkTask(noteId, id); }
    for (final id in current.difference(taskIds)) { await unlinkTask(noteId, id); }
  }
}

@DriftAccessor(tables: [CalendarEvents])
class CalendarDao extends DatabaseAccessor<AppDatabase>
    with _$CalendarDaoMixin {
  CalendarDao(super.db);

  Stream<List<CalendarEvent>> watchAll() => (select(calendarEvents)
        ..orderBy([
          (e) => OrderingTerm(expression: e.timeSlot),
          (e) => OrderingTerm(expression: e.id),
        ]))
      .watch();

  Future<int> insertEvent(CalendarEventsCompanion entry) =>
      into(calendarEvents).insert(entry);

  Future<void> acceptInvite(int id) =>
      (update(calendarEvents)..where((e) => e.id.equals(id)))
          .write(const CalendarEventsCompanion(isInvite: Value(false)));

  Future<CalendarEvent?> getEvent(int id) =>
      (select(calendarEvents)..where((e) => e.id.equals(id))).getSingleOrNull();

  Future<void> updateEvent(int id, CalendarEventsCompanion companion) =>
      (update(calendarEvents)..where((e) => e.id.equals(id))).write(companion);

  Future<void> deleteEvent(int id) =>
      (delete(calendarEvents)..where((e) => e.id.equals(id))).go();
}

@DriftAccessor(tables: [CustomLists, CustomListItems])
class ListsDao extends DatabaseAccessor<AppDatabase> with _$ListsDaoMixin {
  ListsDao(super.db);

  Stream<List<CustomList>> watchAll() =>
      (select(customLists)
        ..orderBy([(l) => OrderingTerm(expression: l.createdAt, mode: OrderingMode.desc)]))
          .watch();

  Stream<List<CustomListItem>> watchItems(int listId) =>
      (select(customListItems)
        ..where((i) => i.listId.equals(listId))
        ..orderBy([(i) => OrderingTerm(expression: i.sortOrder)]))
          .watch();

  Stream<List<CustomListItem>> watchAllItems() =>
      (select(customListItems)..orderBy([(i) => OrderingTerm(expression: i.sortOrder)])).watch();

  Future<int> createList(CustomListsCompanion entry) =>
      into(customLists).insert(entry);

  Future<int> addItem(CustomListItemsCompanion entry) =>
      into(customListItems).insert(entry);

  Future<void> toggleItem(int id, bool done) =>
      (update(customListItems)..where((i) => i.id.equals(id)))
          .write(CustomListItemsCompanion(isDone: Value(done)));

  Future<void> deleteList(int id) =>
      (delete(customLists)..where((l) => l.id.equals(id))).go();

  Future<void> deleteItem(int id) =>
      (delete(customListItems)..where((i) => i.id.equals(id))).go();

  Future<void> updateListTitle(int id, String title) =>
      (update(customLists)..where((l) => l.id.equals(id)))
          .write(CustomListsCompanion(title: Value(title)));

  Future<void> updateList(int id, CustomListsCompanion data) =>
      (update(customLists)..where((l) => l.id.equals(id))).write(data);

  Future<bool> isEmpty() async =>
      (await (select(customLists)..limit(1)).get()).isEmpty;

  Future<void> seedDefaults() async {
    final seeds = [
      ('🛒', 'Grocery Shopping', ['Milk', 'Eggs', 'Bread', 'Fruits', 'Vegetables', 'Cooking oil']),
      ('💳', 'Pay Bills',        ['Electricity', 'Internet', 'Rent', 'Phone bill', 'Insurance']),
      ('🛍️', 'Wish List',        ['Wireless earbuds', 'New book', 'Running shoes']),
      ('📦', 'Packing List',     ['Passport / ID', 'Phone charger', 'Clothes', 'Toiletries', 'Laptop']),
      ('🧹', 'Chores',           ['Vacuum floors', 'Do laundry', 'Clean kitchen', 'Take out trash']),
      ('💊', 'Medications',      <String>[]),
      ('📚', 'Books to Read',    <String>[]),
      ('🎁', 'Gift Ideas',       <String>[]),
    ];
    for (final (emoji, title, items) in seeds) {
      final id = await createList(CustomListsCompanion(
        emoji: Value(emoji),
        title: Value(title),
      ));
      for (int i = 0; i < items.length; i++) {
        await addItem(CustomListItemsCompanion(
          listId:    Value(id),
          content:   Value(items[i]),
          sortOrder: Value(i),
        ));
      }
    }
  }
}

@DriftAccessor(tables: [KaalDatabases, DbProperties, DbRows])
class DatabasesDao extends DatabaseAccessor<AppDatabase> with _$DatabasesDaoMixin {
  DatabasesDao(super.db);

  // ── Databases ─────────────────────────────────────────────────────────────
  Stream<List<KaalDatabase>> watchDatabases() => (select(kaalDatabases)
        ..orderBy([(d) => OrderingTerm(expression: d.createdAt, mode: OrderingMode.desc)]))
      .watch();

  Stream<KaalDatabase?> watchDatabase(int id) =>
      (select(kaalDatabases)..where((d) => d.id.equals(id))).watchSingleOrNull();

  Future<int> createDatabase(KaalDatabasesCompanion entry) =>
      into(kaalDatabases).insert(entry);

  Future<void> updateDatabase(int id, KaalDatabasesCompanion data) =>
      (update(kaalDatabases)..where((d) => d.id.equals(id))).write(data);

  Future<void> deleteDatabase(int id) =>
      (delete(kaalDatabases)..where((d) => d.id.equals(id))).go();

  // ── Properties ────────────────────────────────────────────────────────────
  Stream<List<DbProperty>> watchProperties(int dbId) => (select(dbProperties)
        ..where((p) => p.databaseId.equals(dbId))
        ..orderBy([(p) => OrderingTerm(expression: p.sortOrder)]))
      .watch();

  Future<void> upsertProperty(DbPropertiesCompanion entry) =>
      into(dbProperties).insertOnConflictUpdate(entry);

  Future<void> deleteProperty(String id) =>
      (delete(dbProperties)..where((p) => p.id.equals(id))).go();

  // ── Rows ──────────────────────────────────────────────────────────────────
  Stream<List<DbRow>> watchRows(int dbId) => (select(dbRows)
        ..where((r) => r.databaseId.equals(dbId))
        ..orderBy([(r) => OrderingTerm(expression: r.sortOrder)]))
      .watch();

  Future<void> upsertRow(DbRowsCompanion entry) =>
      into(dbRows).insertOnConflictUpdate(entry);

  Future<void> updateRowCells(String id, String cellsJson) =>
      (update(dbRows)..where((r) => r.id.equals(id)))
          .write(DbRowsCompanion(cells: Value(cellsJson)));

  Future<void> deleteRow(String id) =>
      (delete(dbRows)..where((r) => r.id.equals(id))).go();

  // ── Cross-database (for global search) ──────────────────────────────────────
  Stream<List<DbRow>> watchAllRows() => select(dbRows).watch();
  Stream<List<DbProperty>> watchAllProperties() => select(dbProperties).watch();
}

// ── Database ──────────────────────────────────────────────────────────────────

@DriftDatabase(
  tables: [
    Tasks,
    Subtasks,
    Habits,
    SubHabits,
    HabitLogs,
    Goals,
    GoalTaskLinks,
    GoalHabitLinks,
    Notes,
    NoteTags,
    NoteTaskLinks,
    CalendarEvents,
    CustomLists,
    CustomListItems,
    FocusSessions,
    KaalDatabases,
    DbProperties,
    DbRows,
  ],
  daos: [TasksDao, HabitsDao, GoalsDao, NotesDao, CalendarDao, ListsDao, FocusDao, DatabasesDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? openDatabaseConnection());

  // Returns a live stream of Task rows linked to a goal.
  Stream<List<Task>> watchLinkedTasks(int goalId) {
    final q = select(tasks).join([
      innerJoin(goalTaskLinks, goalTaskLinks.taskId.equalsExp(tasks.id)),
    ])..where(goalTaskLinks.goalId.equals(goalId));
    return q.watch().map((rows) => rows.map((r) => r.readTable(tasks)).toList());
  }

  // Returns a live stream of Task rows linked to a note.
  Stream<List<Task>> watchNoteLinkedTasks(int noteId) {
    final q = select(tasks).join([
      innerJoin(noteTaskLinks, noteTaskLinks.taskId.equalsExp(tasks.id)),
    ])..where(noteTaskLinks.noteId.equals(noteId));
    return q.watch().map((rows) => rows.map((r) => r.readTable(tasks)).toList());
  }

  // Recomputes progressPct and linkedLabel for a goal from its linked task completion.
  Future<void> recomputeGoalProgress(int goalId) async {
    final links = await (select(goalTaskLinks)..where((l) => l.goalId.equals(goalId))).get();
    if (links.isEmpty) return;
    final taskIds  = links.map((l) => l.taskId).toList();
    final taskRows = await (select(tasks)..where((t) => t.id.isIn(taskIds))).get();
    final done     = taskRows.where((t) => t.isDone).length;
    final total    = links.length;
    await (update(goals)..where((g) => g.id.equals(goalId))).write(GoalsCompanion(
      progressPct:  Value(total > 0 ? done / total : 0.0),
      linkedLabel:  Value('Linked tasks · $done/$total'),
    ));
  }

  // Called from TasksDao.toggleDone — finds every goal linked to this task and recomputes.
  Future<void> recomputeGoalForTask(int taskId) async {
    final links = await (select(goalTaskLinks)..where((l) => l.taskId.equals(taskId))).get();
    for (final link in links) {
      await recomputeGoalProgress(link.goalId);
    }
  }

  /// SQLite ships with foreign keys OFF per connection, so every
  /// `onDelete: cascade` in lib/data/tables was silently ignored and deletes
  /// left orphans behind. Remove those orphans (sync triggers are installed
  /// first, so other devices drop them too), then turn enforcement on.
  // ponytail: cleanup runs every open; it's a no-op once clean. Move behind a
  // sync_state flag if launch time ever shows it.
  Future<void> enforceForeignKeys() async {
    const children = {
      'subtasks': ('task_id', 'tasks'),
      'sub_habits': ('habit_id', 'habits'),
      'habit_logs': ('habit_id', 'habits'),
      'goal_task_links': ('goal_id', 'goals'),
      'goal_habit_links': ('goal_id', 'goals'),
      'note_tags': ('note_id', 'notes'),
      'note_task_links': ('note_id', 'notes'),
      'custom_list_items': ('list_id', 'custom_lists'),
      'db_properties': ('database_id', 'kaal_databases'),
      'db_rows': ('database_id', 'kaal_databases'),
    };
    for (final MapEntry(key: table, value: (col, parent)) in children.entries) {
      await customStatement(
          'DELETE FROM $table WHERE "$col" NOT IN (SELECT id FROM $parent)');
    }
    await customStatement('UPDATE custom_lists SET parent_id = NULL WHERE parent_id IS NOT NULL '
        'AND parent_id NOT IN (SELECT id FROM custom_lists)');
    await customStatement('PRAGMA foreign_keys = ON');
  }

  @override
  int get schemaVersion => 17;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    // Fresh install: create all tables at current schema, skip onUpgrade entirely.
    onCreate: (m) => m.createAll(),
    beforeOpen: (_) async {
      await SyncStore.install(this);
      await enforceForeignKeys();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(tasks, tasks.priority);
        await m.addColumn(tasks, tasks.notes);
      }
      if (from < 3) {
        await m.addColumn(habits, habits.lastCheckedDate);
      }
      if (from < 4) {
        // createTable uses the current Dart schema, which already includes
        // isSkipped — so the v4→v5 addColumn must be guarded.
        await m.createTable(habitLogs);
      }
      if (from < 5) {
        // Guard: if the table was created at v4 with isSkipped already in the
        // Dart schema, the column exists and ALTER TABLE would crash.
        final cols = await customSelect('PRAGMA table_info(habit_logs)').get();
        final hasCol = cols.any((r) => r.read<String>('name') == 'is_skipped');
        if (!hasCol) {
          await m.addColumn(habitLogs, habitLogs.isSkipped);
        }
      }
      if (from < 6) {
        await m.createTable(customLists);
        await m.createTable(customListItems);
      }
      if (from < 7) {
        await m.addColumn(tasks, tasks.timeAllocatedMin);
        await m.addColumn(tasks, tasks.goalWeight);
        await m.addColumn(tasks, tasks.urgency);
        await m.addColumn(tasks, tasks.impact);
        await m.addColumn(tasks, tasks.focusFit);
      }
      if (from < 8) {
        await m.addColumn(goals, goals.deadline);
        await m.addColumn(goals, goals.milestones);
        await m.addColumn(customLists, customLists.parentId);
      }
      if (from < 9) {
        await m.addColumn(customLists, customLists.dueDate);
      }
      if (from < 10) {
        await m.addColumn(customLists, customLists.recurrenceLabel);
      }
      if (from < 11) {
        await m.createTable(focusSessions);
        await m.addColumn(tasks, tasks.totalFocusSeconds);
      }
      if (from < 12) {
        await m.addColumn(habits, habits.scheduledTime);
      }
      if (from < 13) {
        await m.createTable(noteTaskLinks);
      }
      if (from < 14) {
        await m.addColumn(tasks, tasks.labels);
      }
      if (from < 15) {
        await m.addColumn(habits, habits.notes);
        await m.addColumn(goals, goals.notes);
      }
      if (from < 16) {
        await m.createTable(kaalDatabases);
        await m.createTable(dbProperties);
        await m.createTable(dbRows);
      }
      if (from < 17) {
        await m.addColumn(habits, habits.category);
      }
    },
  );
}

