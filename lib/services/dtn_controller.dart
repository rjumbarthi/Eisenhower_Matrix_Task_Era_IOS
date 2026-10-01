import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/database.dart' show Task;
import '../data/providers/database_provider.dart';
import '../data/providers/dtn_provider.dart';
import '../settings/app_launch_prefs.dart';
import '../settings/kaal_settings.dart';
import '../settings/prefs_provider.dart';
import '../data/repositories/focus_session_repository.dart';
import 'dtn_timer.dart';
import 'dtn_widget_bridge.dart';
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
    // Apply a notification tap the moment its callback fires (app alive), not
    // only on the next resume lifecycle — the two race and the resume often
    // wins before the payload is set, dropping the deep link.
    NotificationService.onTapHandled = () {
      if (mounted) _consumePending();
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _consumePending();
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
      _sync();
    } else if (state == AppLifecycleState.paused) {
      // Remember we were just foregrounded, so a quick reopen after Android
      // kills us in the background skips the quote splash (feels like a resume).
      AppLaunchPrefs.recordActive(ref.read(sharedPreferencesProvider));
    }
  }

  // Log the focused time (if any) and mark the task done — same as the Focus
  // card's Done button.
  Future<void> _completeTask(int taskId, int focusedSec) async {
    final db = ref.read(appDatabaseProvider);
    if (focusedSec > 0) {
      final task = await db.tasksDao.getTask(taskId);
      if (task != null) {
        await ref.read(focusSessionRepositoryProvider).logSession(FocusSessionRecord(
          taskId: taskId,
          quadrant: task.quadrant,
          startedAt: DateTime.now().subtract(Duration(seconds: focusedSec)),
          durationSeconds: focusedSec,
          completed: true,
        ));
      }
    }
    await db.tasksDao.toggleDone(taskId, true);
  }

  // Apply a pending notification-button action and any deep-link route.
  Future<void> _consumePending() async {
    // Start/Pause taps from the notification change the timer in prefs.
    await ref.read(dtnTimerProvider.notifier).reload();

    // Foreground Done (app was open when the button was tapped).
    final action = NotificationService.consumePendingDtnAction();
    if (action != null && action.action == kDtnDone) {
      final timer = ref.read(dtnTimerProvider);
      var secs = 0;
      if (timer?.taskId == action.taskId) {
        secs = timer!.elapsedAt(DateTime.now());
        ref.read(dtnTimerProvider.notifier).clear();
      }
      await _completeTask(action.taskId, secs);
    }

    // Background-queued Done/Skip taps — applied without the app having opened.
    final queued = await NotificationService.consumeDtnQueue(
        ref.read(sharedPreferencesProvider));
    if (queued.isNotEmpty) {
      final db = ref.read(appDatabaseProvider);
      for (final e in queued) {
        final sep = e.indexOf(':');
        if (sep < 0) continue;
        final id = int.tryParse(e.substring(sep + 1).split(':').first);
        if (id == null) continue;
        if (e.startsWith('done:')) {
          // done:<taskId>[:<focusedSeconds>]
          final parts = e.split(':');
          final secs = parts.length > 2 ? int.tryParse(parts[2]) ?? 0 : 0;
          await _completeTask(id, secs);
        } else if (e.startsWith('skip:')) {
          ref.read(dtnSkipProvider.notifier).update((s) => {...s, id});
        } else if (e.startsWith('habit:')) {
          // Same as tapping the check on the Habits screen; no-op if already done.
          final h = await db.habitsDao.getHabit(id);
          final c = h?.lastCheckedDate;
          final now = DateTime.now();
          final doneToday = c != null &&
              c.year == now.year && c.month == now.month && c.day == now.day;
          if (h != null && !doneToday) {
            await db.habitsDao.toggleCheckedToday(
                id, true, (h.weeklyFilledCount + 1).clamp(0, 7));
          }
        }
      }
    }

    final route = NotificationService.consumePendingRoute();
    if (route != null) widget.router.go(route);
  }

  // Show or cancel the ongoing card to match current state.
  Future<void> _sync() async {
    if (!mounted) return;
    final enabled = ref.read(kaalSettingsProvider).sw('dtnNotif');
    final task    = ref.read(dtnTaskProvider);
    final svc     = ref.read(notificationServiceProvider);
    if (enabled && task != null) {
      final timer = ref.read(dtnTimerProvider);
      await svc.showDtnCard(
        taskId: task.id,
        title: task.title,
        quadrant: task.quadrant,
        totalSec: dtnSessionMins(task.timeAllocatedMin, task.quadrant) * 60,
        timer: timer?.taskId == task.id ? timer : null,
        lockScreen: ref.read(kaalSettingsProvider).sw('dtnLockScreen'),
        actions: ref.read(kaalSettingsProvider).sw('notifCheckIn'),
      );
      // This task's card already has ✓ Done — drop its separate due alert.
      if (ref.read(kaalSettingsProvider).sw('notifCheckIn')) {
        await svc.cancelTaskReminder(task.id);
      }
      await DtnWidgetBridge.update(title: task.title, meta: 'Q${task.quadrant}');
    } else {
      await svc.cancelDtn();
      await DtnWidgetBridge.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Refresh the card whenever the top task changes or the setting flips.
    ref.listen<Task?>(dtnTaskProvider, (_, _) => _sync());
    ref.listen<bool>(
      kaalSettingsProvider.select((s) => s.sw('dtnNotif')),
      (_, _) => _sync(),
    );
    ref.listen<bool>(
      kaalSettingsProvider.select((s) => s.sw('notifCheckIn')),
      (_, _) => _sync(),
    );
    // Start/Pause/Done on the Focus card → mirror on the notification.
    ref.listen<DtnTimer?>(dtnTimerProvider, (_, _) => _sync());
    return widget.child;
  }
}
