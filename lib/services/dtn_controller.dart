import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/database.dart' show CalendarEvent, Task, TasksCompanion;
import '../data/providers/calendar_provider.dart';
import '../data/providers/database_provider.dart';
import '../data/providers/habits_provider.dart';
import '../data/providers/lists_provider.dart';
import '../data/providers/dtn_provider.dart';
import '../data/providers/pomodoro_provider.dart';
import '../data/providers/tasks_provider.dart';
import '../settings/app_launch_prefs.dart';
import '../settings/kaal_settings.dart';
import '../settings/prefs_provider.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';
import '../widgets/quad_names.dart';
import 'dtn_widget_bridge.dart';
import 'matrix_widget_bridge.dart';
import 'widget_io.dart';
import 'notification_service.dart';

/// Keeps the ongoing "Do The Next" notification in sync with the current DTN
/// task + the `dtnNotif` setting, and applies button taps (Done / Skip / Focus)
/// once the app is in the foreground.
class DtnController extends ConsumerStatefulWidget {
  final GoRouter router;
  final Widget child;
  const DtnController({super.key, required this.router, required this.child});

  @override
  ConsumerState<DtnController> createState() => _DtnControllerState();
}

class _DtnControllerState extends ConsumerState<DtnController>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (WidgetIO.isMac) {
      // A widget button pressed while the app runs behind other windows.
      WidgetIO.channel.setMethodCallHandler((call) async {
        if (call.method == 'changed') await _consumeWidgetActions();
      });
    }
    // Apply a notification tap the moment its callback fires (app alive), not
    // only on the next resume lifecycle — the two race and the resume often
    // wins before the payload is set, dropping the deep link.
    NotificationService.onTapHandled = () {
      if (mounted) _consumePending();
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _consumePending();
      Future.delayed(const Duration(seconds: 1), _consumeWidgetActions);
      _sync();
    });
  }

  @override
  void dispose() {
    if (NotificationService.onTapHandled != null) {
      NotificationService.onTapHandled = null;
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _consumePending();
      // A widget button that opens the app can queue its action just after resume.
      Future.delayed(const Duration(seconds: 1), _consumeWidgetActions);
      _sync();
    } else if (state == AppLifecycleState.paused) {
      // Remember we were just foregrounded, so a quick reopen after Android
      // kills us in the background skips the quote splash (feels like a resume).
      AppLaunchPrefs.recordActive(ref.read(sharedPreferencesProvider));
    }
  }

  // Apply buttons tapped on the iOS widgets (Done / Start / Add).
  Future<void> _consumeWidgetActions() async {
    if (!mounted) return;
    final actions = await DtnWidgetBridge.takeActions();
    final voiceTasks = await DtnWidgetBridge.takeVoiceTasks();
    if (!mounted || (actions.isEmpty && voiceTasks.isEmpty)) return;
    final db = ref.read(appDatabaseProvider);
    for (final title in voiceTasks) {
      await db.tasksDao.insertTask(
          TasksCompanion(title: Value(title), quadrant: const Value(2)));
      if (!mounted) return;
    }
    for (final (action, id) in actions) {
      // "hdone20261203": habit check-in, with the day it was tapped.
      if (RegExp(r'^h(un)?done(\d{4})(\d\d)(\d\d)$').firstMatch(action) case final m?) {
        final check = m[1] == null;
        final habit = await db.habitsDao.getHabit(id);
        if (habit == null) continue; // deleted since
        await db.habitsDao.toggleCheckedToday(
            id, check, (habit.weeklyFilledCount + (check ? 1 : -1)).clamp(0, 7),
            on: DateTime(int.parse(m[2]!), int.parse(m[3]!), int.parse(m[4]!)));
        if (!mounted) return;
        continue;
      }
      switch (action) {
        case 'done':
          await db.tasksDao.toggleDone(id, true);
          if (!mounted) return;
          if (ref.read(pomodoroProvider).taskId == id) {
            ref.read(pomodoroProvider.notifier).reset();
          }
        case 'start':
          final task = await db.tasksDao.getTask(id);
          if (!mounted) return;
          if (task == null || task.isDone) continue;
          ref.read(pomodoroProvider.notifier)
              .start(id, (task.timeAllocatedMin ?? 25) * 60);
          widget.router.go('/tasks/taskdetail/$id');
        case 'ldone' || 'lundone':
          await db.listsDao.toggleItem(id, action == 'ldone');
          if (!mounted) return;
        case 'undone':
          await db.tasksDao.toggleDone(id, false);
          if (!mounted) return;
        case 'focus':
          final top = ref.read(dtnTaskProvider);
          if (top == null) {
            widget.router.go('/tasks');
          } else {
            ref.read(pomodoroProvider.notifier)
                .start(top.id, (top.timeAllocatedMin ?? 25) * 60);
            widget.router.go('/tasks/taskdetail/${top.id}');
          }
        case 'add':
          widget.router.go('/tasks/quickadd');
        case 'addq':
          widget.router.go('/tasks/quickadd?q=$id');
      }
    }
  }

  // Apply a pending notification-button action and any deep-link route.
  Future<void> _consumePending() async {
    // Pick up any Start/Pause the background isolate applied directly to disk
    // while the app was closed — the live provider's in-memory state would
    // otherwise be stale until this runs.
    ref.read(pomodoroProvider.notifier).refreshFromDisk();

    await _consumeWidgetActions();
    if (!mounted) return;

    // Foreground action (app was open when the button was tapped).
    final action = NotificationService.consumePendingDtnAction();
    if (action != null) {
      final db = ref.read(appDatabaseProvider);
      switch (action.action) {
        case kDtnDone:
          await db.tasksDao.toggleDone(action.taskId, true);
          if (ref.read(pomodoroProvider).taskId == action.taskId) {
            ref.read(pomodoroProvider.notifier).reset();
          }
          break;
        case kDtnStart:
          ref.read(pomodoroProvider.notifier)
              .start(action.taskId, action.durationSec);
          break;
        case kDtnPause:
          ref.read(pomodoroProvider.notifier).pause();
          break;
      }
    }

    // Background-queued Done taps — applied without the app having opened.
    final queued = await NotificationService.consumeDtnQueue(
        ref.read(sharedPreferencesProvider));
    if (queued.isNotEmpty) {
      final db = ref.read(appDatabaseProvider);
      for (final e in queued) {
        final sep = e.indexOf(':');
        if (sep < 0) continue;
        final id = int.tryParse(e.substring(sep + 1));
        if (id == null) continue;
        if (e.startsWith('done:')) {
          await db.tasksDao.toggleDone(id, true);
          if (ref.read(pomodoroProvider).taskId == id) {
            ref.read(pomodoroProvider.notifier).reset();
          }
        }
      }
    }

    final route = NotificationService.consumePendingRoute();
    if (route != null) widget.router.go(route);
  }

  // Feed the iOS matrix, calendar and year widgets.
  Future<void> _syncBoard() async {
    if (!mounted || !MatrixWidgetBridge.supported) return;
    final tasks = ref.read(allTasksProvider).valueOrNull;
    final habits = ref.read(habitsProvider).valueOrNull;
    if (tasks == null || habits == null) return; // not loaded yet — don't blank the widgets
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    final logs = await ref.read(appDatabaseProvider).habitsDao
        .watchWeekLogs(monday, DateTime(monday.year, monday.month, monday.day + 7)).first;
    if (!mounted) return;
    await MatrixWidgetBridge.update(buildWidgetBoard(
      tasks: sortDtn(tasks, useScore: ref.read(kaalSettingsProvider).sw('scoreRec')),
      events: ref.read(calendarEventsProvider).valueOrNull ?? const [],
      quadNames: [for (var q = 1; q <= 4; q++) context.quadName(q)],
      habits: habits,
      lists: ref.read(listsProvider).valueOrNull ?? const [],
      listItems: ref.read(allListItemsProvider).valueOrNull ?? const [],
      weekLogs: logs,
      habitBars: ref.read(habitBarsProvider),
      look: _widgetLook(),
      now: now,
    ));
  }

  /// Theme and backdrop every native widget draws with (WidgetActions.swift `Look`,
  /// DtnWidgetProvider.kt).
  Map<String, dynamic> _widgetLook() {
    final s = ref.read(kaalSettingsProvider);
    final theme = context.getInheritedWidgetOfExactType<KaalTheme>()?.data;
    return {
      'theme': s.theme,
      'font': theme?.fontFamily ?? '',
      'accent': (theme?.colors.accent ?? KaalColors.acc).toARGB32(),
      'glass': s.sw('widgetGlass'),
      'opacity': s.widgetOpacity,
      'left': s.sw('leftHanded'),
    };
  }

  Future<void> _syncDtnWidget() async {
    final task = ref.read(dtnTaskProvider);
    await DtnWidgetBridge.update(
      title: task?.title ?? 'Nothing queued',
      meta: task != null ? 'Q${task.quadrant}' : 'Do This Task Now',
      tasks: task != null ? ref.read(dtnListProvider) : const [],
      look: _widgetLook(),
    );
  }

  // Show or cancel the ongoing card to match current state.
  Future<void> _sync() async {
    if (!mounted) return;
    final enabled = ref.read(kaalSettingsProvider).sw('dtnNotif');
    final task    = ref.read(dtnTaskProvider);
    final svc     = ref.read(notificationServiceProvider);
    if (enabled && task != null) {
      final pomo = ref.read(pomodoroProvider);
      final durationSec = (task.timeAllocatedMin ?? 25) * 60;
      await svc.showDtnCard(
        taskId: task.id,
        title: task.title,
        quadrant: task.quadrant,
        durationSec: durationSec,
        running: pomo.taskId == task.id && pomo.running,
        paused: pomo.taskId == task.id && !pomo.running && pomo.elapsedSecAtPause > 0,
        lockScreen: ref.read(kaalSettingsProvider).sw('dtnLockScreen'),
      );
    } else {
      await svc.cancelDtn();
    }
    if (!mounted) return;
    await _syncBoard();
    if (!mounted) return;
    // The widget is independent of the notification setting.
    await _syncDtnWidget();
  }

  @override
  Widget build(BuildContext context) {
    // Refresh the card whenever the top task changes, the setting flips, or
    // the Pomodoro session's running state changes (so the Start/Pause button
    // on the card stays in sync with what the Timer screen is doing).
    ref.listen<List<Task>>(dtnListProvider, (_, _) => _sync());
    if (MatrixWidgetBridge.supported) {
      ref.listen<AsyncValue<List<Task>>>(allTasksProvider, (_, _) => _syncBoard());
      ref.listen(habitsProvider, (_, _) => _syncBoard());
      ref.listen(habitBarsProvider, (_, _) => _syncBoard());
      ref.listen(listsProvider, (_, _) => _syncBoard());
      ref.listen(allListItemsProvider, (_, _) => _syncBoard());
      ref.listen<AsyncValue<List<CalendarEvent>>>(
          calendarEventsProvider, (_, _) => _syncBoard());
      ref.listen(
          kaalSettingsProvider.select((s) => (s.quadNames.join('|'), s.qnames, s.lang)),
          (_, _) => _syncBoard());
    }
    ref.listen(
        kaalSettingsProvider.select((s) => (s.theme, s.font, s.accent, s.sw('widgetGlass'), s.widgetOpacity, s.sw('leftHanded'))),
        // After the rebuild, so the new theme is the one read.
        (_, _) => WidgetsBinding.instance.addPostFrameCallback((_) async {
              if (!mounted) return;
              await _syncBoard();
              if (mounted) await _syncDtnWidget();
            }));
    ref.listen<bool>(
      kaalSettingsProvider.select((s) => s.sw('dtnNotif')),
      (_, _) => _sync(),
    );
    // select, not a bare listen — pomodoroProvider.touch() emits a new state
    // every second while running (to drive the Timer screen's countdown); the
    // DTN card only needs to refresh when (taskId, running) actually changes,
    // not every second, or this would re-post the notification every second.
    ref.listen<(int, bool)>(
      pomodoroProvider.select((s) => (s.taskId, s.running)),
      (_, _) => _sync(),
    );
    return widget.child;
  }
}
