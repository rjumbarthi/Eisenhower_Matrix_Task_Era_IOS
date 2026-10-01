import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz_data;

import '../data/database.dart';
import '../data/reminder.dart';
import '../routing/routes.dart';
import '../util/platform_layout.dart';
import 'dtn_timer.dart';

// ── Android channel IDs ───────────────────────────────────────────────────────
const _chTasks    = 'kaal_tasks';
const _chHabits   = 'kaal_habits';
const _chGoals    = 'kaal_goals';
const _chCalendar = 'kaal_calendar';
const _chInbox    = 'kaal_inbox';
const _chFocus    = 'kaal_focus';
const _chDtn      = 'kaal_dtn';
const _chReminders = 'kaal_reminders';
const _chAlarms    = 'kaal_alarms';

// ── DTN notification action ids ───────────────────────────────────────────────
const kDtnStart = 'dtn_start'; // also Resume when paused
const kDtnPause = 'dtn_pause';
const kDtnDone  = 'dtn_done';
const kDtnNotifId = 7000;

// ── Check-in from notifications (Settings › Notifications › Quick Actions) ────
const kHabitDone = 'habit_done';
const _catDtnIdle   = 'kaal_dtn_idle';   // iOS category: Start / Done
const _catDtnRun    = 'kaal_dtn_run';    // iOS category: Pause / Done
const _catDtnPaused = 'kaal_dtn_paused'; // iOS category: Resume / Done
const _catTask  = 'kaal_task';  // iOS category: Done
const _catHabit = 'kaal_habit'; // iOS category: Done

// Registered on every initialize() (main + background isolates) — iOS replaces
// the category set on each call, so all inits must pass the same list.
final _iosInit = DarwinInitializationSettings(
  requestAlertPermission: false,
  requestBadgePermission: false,
  requestSoundPermission: false,
  notificationCategories: [
    DarwinNotificationCategory(_catDtnIdle, actions: [
      DarwinNotificationAction.plain(kDtnStart, '▶ Start'),
      DarwinNotificationAction.plain(kDtnDone, '✓ Done'),
    ]),
    DarwinNotificationCategory(_catDtnRun, actions: [
      DarwinNotificationAction.plain(kDtnPause, '⏸ Pause'),
      DarwinNotificationAction.plain(kDtnDone, '✓ Done'),
    ]),
    DarwinNotificationCategory(_catDtnPaused, actions: [
      DarwinNotificationAction.plain(kDtnStart, '▶ Resume'),
      DarwinNotificationAction.plain(kDtnDone, '✓ Done'),
    ]),
    DarwinNotificationCategory(_catTask, actions: [
      DarwinNotificationAction.plain(kDtnDone, '✓ Done'),
    ]),
    DarwinNotificationCategory(_catHabit, actions: [
      DarwinNotificationAction.plain(kHabitDone, '✓ Done'),
    ]),
  ],
);

InitializationSettings get _initSettings => InitializationSettings(
      android: const AndroidInitializationSettings('ic_stat_focus'),
      iOS: _iosInit,
    );

// ── DTN card rendering (shared by the app and the background isolate) ────────

/// What the DTN card shows — saved so the background isolate can redraw it
/// after Start/Pause without the app running.
const _kDtnCardKey = 'kaal.dtn.card';

String _hhmm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
String _mmss(int s) =>
    '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

Future<void> _postDtnCard(FlutterLocalNotificationsPlugin plugin,
    Map<String, dynamic> card, DtnTimer? timer) async {
  final q        = card['quadrant'] as int;
  final actions  = card['actions'] as bool;
  final endsAt   = timer?.endsAt; // non-null only while running
  final running  = endsAt != null;
  final paused   = timer != null && !running;
  final now      = DateTime.now();
  final heading  = running
      ? '▶ Focusing · ends ${_hhmm(endsAt)}  ·  Q$q'
      : paused
          ? '⏸ Paused · ${_mmss(timer.remainingAt(now))} left  ·  Q$q'
          : '▶ Do The Next  ·  Q$q';
  final first = running ? kDtnPause : kDtnStart;
  final firstLabel = running ? '⏸ Pause' : paused ? '▶ Resume' : '▶ Start';
  await plugin.show(
    kDtnNotifId,
    heading,
    card['title'] as String,
    NotificationDetails(
      android: AndroidNotificationDetails(
        _chDtn, 'Do The Next',
        icon: 'ic_stat_focus',
        importance: Importance.low,
        priority: Priority.low,
        ongoing: true,
        autoCancel: false,
        onlyAlertOnce: true,
        // Live countdown in the shade while running.
        showWhen: running,
        usesChronometer: running,
        chronometerCountDown: running,
        when: endsAt?.millisecondsSinceEpoch,
        category: AndroidNotificationCategory.recommendation,
        visibility: (card['lockScreen'] as bool)
            ? NotificationVisibility.public
            : NotificationVisibility.secret,
        // All run in the background isolate — never opens the app.
        actions: actions ? [
          AndroidNotificationAction(first, firstLabel, showsUserInterface: false),
          const AndroidNotificationAction(kDtnDone, '✓ Done', showsUserInterface: false),
        ] : null,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: false, presentBadge: false, presentSound: false,
        categoryIdentifier: !actions ? null
            : running ? _catDtnRun : paused ? _catDtnPaused : _catDtnIdle),
    ),
    payload: 'dtn:${card['taskId']}',
  );
}

/// Apply a DTN Start/Pause tap to the stored timer and redraw the card.
Future<void> _applyDtnTimerButton(
    FlutterLocalNotificationsPlugin plugin, String action, int taskId) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final raw = prefs.getString(_kDtnCardKey);
  if (raw == null) return;
  final card = jsonDecode(raw) as Map<String, dynamic>;
  if (card['taskId'] != taskId) return; // stale card
  final now = DateTime.now();
  var timer = DtnTimer.read(prefs);
  if (timer?.taskId != taskId) timer = null;
  if (action == kDtnStart) {
    timer = timer == null
        ? DtnTimer.start(taskId, card['totalSec'] as int, now)
        : timer.resumedAt(now);
  } else if (action == kDtnPause) {
    if (timer == null) return;
    timer = timer.pausedAt(now);
  }
  await DtnTimer.write(prefs, timer);
  await _postDtnCard(plugin, card, timer);
}

// ── Reminder/Alarm notification action ids ────────────────────────────────────
const kReminderSnooze   = 'rem_snooze';
const kReminderDismiss  = 'rem_dismiss';
const kReminderSnoozeMin = 10;

// Title/details shared by the instance scheduler and the background snooze
// handler (which runs in a separate isolate and can't call instance methods).
String _reminderTitle(String label, bool isAlarm) =>
    isAlarm ? '⏰ ${label.isEmpty ? "Alarm" : label}' : '🔔 ${label.isEmpty ? "Reminder" : label}';

AndroidNotificationDetails _reminderAndroidDetails(bool isAlarm) =>
    AndroidNotificationDetails(
      isAlarm ? _chAlarms : _chReminders,
      isAlarm ? 'Alarms' : 'Reminders',
      icon: 'ic_stat_focus',
      importance: isAlarm ? Importance.max : Importance.high,
      priority:   isAlarm ? Priority.max   : Priority.high,
      fullScreenIntent: isAlarm,
      category: isAlarm
          ? AndroidNotificationCategory.alarm
          : AndroidNotificationCategory.reminder,
      audioAttributesUsage:
          isAlarm ? AudioAttributesUsage.alarm : AudioAttributesUsage.notification,
      actions: const [
        AndroidNotificationAction(kReminderSnooze, 'Snooze 10m', showsUserInterface: false),
        AndroidNotificationAction(kReminderDismiss, 'Dismiss',
            showsUserInterface: false, cancelNotification: true),
      ],
    );

// Notification id blocks for reminders (9000–9499) and their snoozes (9500–9999)
// — separate so snoozing a *repeating* reminder doesn't overwrite its schedule.
int _reminderNotifIdOf(int id) => 9000 + (id % 500);
int _snoozeNotifIdOf(int id)   => 9500 + (id % 500);

/// A pending action from a DTN notification button, consumed by the app once
/// providers are ready. action is one of kDtnDone/kDtnSkip/kDtnFocus.
class DtnPendingAction {
  final String action;
  final int taskId;
  const DtnPendingAction(this.action, this.taskId);
}

/// SharedPreferences key holding notification actions tapped while the app was
/// in the background — entries are `done:<taskId>` / `skip:<taskId>` /
/// `habit:<habitId>`. Drained on next resume.
const _kDtnQueueKey = 'kaal.dtn.pending';

Future<void> _queueAction(String entry) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload(); // another isolate may have written since this one cached
  final queue = prefs.getStringList(_kDtnQueueKey) ?? <String>[];
  queue.add(entry);
  await prefs.setStringList(_kDtnQueueKey, queue);
}

/// Background-isolate entry point for action buttons tapped while the app is
/// backgrounded or terminated (all `showsUserInterface: false`). It runs in a
/// separate isolate with no access to the app's providers/DB.
///  • DTN Start/Pause → timer updated in prefs and the card redrawn right here.
///  • DTN / task / habit Done → queued to SharedPreferences; applied on next open.
///  • Reminder/Alarm Snooze → re-armed +10 min directly from this isolate, so it
///    works even when the app is fully killed (never needs to open the app).
@pragma('vm:entry-point')
Future<void> notificationBackgroundResponse(NotificationResponse r) async {
  final payload = r.payload;
  final action  = r.actionId;
  if (payload == null) return;

  if (payload.startsWith('habit:')) {
    if (action != kHabitDone) return;
    final id = int.tryParse(payload.substring(6));
    if (id == null) return;
    await _queueAction('habit:$id');
    try {
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(_initSettings);
      if (r.id != null) await plugin.cancel(r.id!);
    } catch (_) {/* best-effort */}
    return;
  }

  // dtn:<id> = the ongoing DTN card; task:<id> = a due reminder with ✓ Done.
  if (payload.startsWith('dtn:') || payload.startsWith('task:')) {
    final id = int.tryParse(payload.substring(payload.indexOf(':') + 1));
    if (id == null) return;
    if (action == kDtnStart || action == kDtnPause) {
      try {
        final plugin = FlutterLocalNotificationsPlugin();
        await plugin.initialize(_initSettings);
        await _applyDtnTimerButton(plugin, action!, id);
      } catch (_) {/* best-effort — the app resyncs the card on open */}
      return;
    }
    if (action != kDtnDone) return;
    // done:<taskId>:<focusedSeconds> — the app logs the session and marks it done.
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final timer = DtnTimer.read(prefs);
    final secs = timer?.taskId == id ? timer!.elapsedAt(DateTime.now()) : 0;
    if (timer?.taskId == id) await DtnTimer.write(prefs, null);
    await _queueAction('done:$id:$secs');
    // Dismiss the ongoing card right now so the tap has an immediate visible
    // effect. Without this, the card (ongoing + autoCancel:false) just sits
    // there unchanged and the action looks like it did nothing — it's only
    // applied to the DB silently on the next app open. This runs in the
    // background isolate, so init a fresh plugin instance to cancel by id.
    try {
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(_initSettings);
      await plugin.cancel(r.id ?? kDtnNotifId);
    } catch (_) {/* best-effort — the app resync cancels/refreshes it anyway */}
    return;
  }

  if (payload.startsWith('rem:') && action == kReminderSnooze) {
    try {
      final data = jsonDecode(payload.substring(4)) as Map<String, dynamic>;
      final id      = data['id'] as int;
      final label   = (data['label'] as String?) ?? '';
      final isAlarm = (data['isAlarm'] as bool?) ?? false;
      tz_data.initializeTimeZones();
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(_initSettings);
      final when = tz.TZDateTime.now(tz.local).add(const Duration(minutes: kReminderSnoozeMin));
      await plugin.zonedSchedule(
        _snoozeNotifIdOf(id),
        _reminderTitle(label, isAlarm),
        isAlarm ? 'Alarm (snoozed)' : 'Reminder (snoozed)',
        when,
        NotificationDetails(
          android: _reminderAndroidDetails(isAlarm),
          iOS: const DarwinNotificationDetails(
              presentAlert: true, presentBadge: true, presentSound: true),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        payload: payload,
      );
    } catch (_) {/* best-effort */}
  }
}

// ── Notification ID allocation ────────────────────────────────────────────────
// 1000  tasks morning briefing
// 1050  tasks overdue digest
// 1100–1199  per-task due reminders  (1100 + taskId % 100)
// 2000  habits daily 8am
// 2001  habits streak at risk 9pm
// 2100–2199  per-habit check-in with ✓ Done (2100 + habitId % 100)
// 3000  goals weekly Friday check-in
// 3001  weekly review Sunday reminder
// 3100–3199  goal deadline 7-day  (3100 + goalId % 100)
// 3200–3299  goal deadline 1-day  (3200 + goalId % 100)
// 4000–4099  calendar 15-min      (4000 + eventId % 100)
// 5000  inbox daily digest 8:30am
// 6000  pomodoro complete (immediate show)

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool get isReady => _ready;

  // ── Pending deep-link from notification tap ────────────────────────────────
  // flutter_local_notifications calls the tap handler outside widget tree;
  // store the payload and let the router consume it on next build.
  static String? _pendingRoute;
  static String? consumePendingRoute() {
    final r = _pendingRoute;
    _pendingRoute = null;
    return r;
  }

  // DTN notification button taps land here (foreground or app-launch) and are
  // consumed by the DtnController once the widget tree + DB are ready.
  static DtnPendingAction? _pendingDtnAction;
  static DtnPendingAction? consumePendingDtnAction() {
    final a = _pendingDtnAction;
    _pendingDtnAction = null;
    return a;
  }

  /// Drain DTN Done/Skip actions that were tapped while the app was backgrounded
  /// (queued by [notificationBackgroundResponse]). Returns `done:<id>`/`skip:<id>`.
  static Future<List<String>> consumeDtnQueue(SharedPreferences prefs) async {
    final q = prefs.getStringList(_kDtnQueueKey) ?? const <String>[];
    if (q.isNotEmpty) await prefs.remove(_kDtnQueueKey);
    return q;
  }

  /// Set by the live app (DtnController) so a notification tap navigates/applies
  /// immediately while the app is alive (foreground OR resumed from background),
  /// instead of waiting on the resume lifecycle — which races with this callback
  /// and would otherwise drop the deep link, opening a "fresh" session.
  static VoidCallback? onTapHandled;

  static void _routeResponse(NotificationResponse r) {
    final payload = r.payload;
    final action  = r.actionId;
    if (payload != null && payload.startsWith('habit:')) {
      final id = int.tryParse(payload.substring(6));
      if (id != null && action == kHabitDone) {
        if (r.id != null) instance._plugin.cancel(r.id!);
        _queueAction('habit:$id').then((_) => onTapHandled?.call());
      } else {
        _pendingRoute = KaalRoutes.habits;
        onTapHandled?.call();
      }
      return;
    }
    if (payload != null && (payload.startsWith('dtn:') || payload.startsWith('task:'))) {
      // payload = "dtn:<taskId>" (DTN card) or "task:<taskId>" (due reminder)
      final id = int.tryParse(payload.substring(payload.indexOf(':') + 1));
      if (id != null) {
        if (action == kDtnStart || action == kDtnPause) {
          _applyDtnTimerButton(instance._plugin, action!, id)
              .then((_) => onTapHandled?.call());
          return;
        } else if (action == kDtnDone) {
          _pendingDtnAction = DtnPendingAction(action!, id);
        } else {
          // Body tap → open the task this card is about, not the dashboard.
          _pendingRoute = '/tasks/taskdetail/$id';
        }
      }
      onTapHandled?.call();
      return;
    }
    if (payload != null && payload.startsWith('rem:')) {
      final data = jsonDecode(payload.substring(4)) as Map<String, dynamic>;
      if (action == kReminderSnooze) {
        instance._snoozeReminder(data['id'] as int,
            (data['label'] as String?) ?? '', (data['isAlarm'] as bool?) ?? false);
      } else if (action != kReminderDismiss) {
        _pendingRoute = KaalRoutes.cal; // body tap → open the calendar (reminders live there)
        onTapHandled?.call();
      }
      return;
    }
    _pendingRoute = payload;
    onTapHandled?.call();
  }

  // ── Init ──────────────────────────────────────────────────────────────────

  Future<void> init() async {
    // flutter_local_notifications v18 supports Android, iOS, macOS, Linux only.
    // Windows desktop is not supported — skip silently.
    if (kIsWeb || isDesktop) return;

    tz_data.initializeTimeZones();

    // White Focus-compass silhouette (notification small icons are monochrome).
    // NB: pass the bare resource name — the plugin does NOT resolve a
    // "@drawable/" prefix and would silently fall back to the launcher icon.
    await _plugin.initialize(
      _initSettings,
      onDidReceiveNotificationResponse: _routeResponse,
      // DTN Done/Skip tapped while backgrounded/terminated land here (separate
      // isolate) and are queued to prefs, so they apply without opening the app.
      onDidReceiveBackgroundNotificationResponse: notificationBackgroundResponse,
    );

    if (!kIsWeb && Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      for (final ch in _androidChannels) {
        await android?.createNotificationChannel(ch);
      }
    }

    // Cold start from a tapped notification: onDidReceiveNotificationResponse
    // does NOT fire when the app was terminated, so read the launch payload here
    // and stash the route/action for the app to consume on first build.
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if ((launch?.didNotificationLaunchApp ?? false) &&
        launch?.notificationResponse != null) {
      _routeResponse(launch!.notificationResponse!);
    }

    _ready = true;
  }

  static const _androidChannels = [
    AndroidNotificationChannel(_chTasks,    'Tasks',
        description: 'Task due dates and overdue alerts', importance: Importance.high),
    AndroidNotificationChannel(_chHabits,   'Habits',
        description: 'Daily habit reminders and streak alerts', importance: Importance.defaultImportance),
    AndroidNotificationChannel(_chGoals,    'Goals',
        description: 'Goal check-ins and deadline reminders', importance: Importance.defaultImportance),
    AndroidNotificationChannel(_chCalendar, 'Calendar',
        description: 'Event reminders', importance: Importance.high),
    AndroidNotificationChannel(_chInbox,    'Inbox',
        description: 'AI-classified inbox digest', importance: Importance.defaultImportance),
    AndroidNotificationChannel(_chFocus,    'Focus',
        description: 'Pomodoro and focus session alerts', importance: Importance.high),
    AndroidNotificationChannel(_chDtn,      'Do The Next',
        description: 'Ongoing card for your current top task',
        importance: Importance.low, playSound: false, enableVibration: false),
    AndroidNotificationChannel(_chReminders, 'Reminders',
        description: 'One-time reminders you set', importance: Importance.high),
    AndroidNotificationChannel(_chAlarms,    'Alarms',
        description: 'Full-screen alarms with an alarm sound',
        importance: Importance.max, playSound: true,
        audioAttributesUsage: AudioAttributesUsage.alarm),
  ];

  // ── Reminders & Alarms (standalone, user-set) ──────────────────────────────

  // Payload carries enough to reschedule a snooze from the background isolate.
  static String _reminderPayload(Reminder r) =>
      'rem:${jsonEncode({'id': r.id, 'label': r.label, 'isAlarm': r.isAlarm})}';

  Future<void> scheduleReminder(Reminder r) async {
    if (!_ready || r.isPast) return;
    final repeat = switch (r.repeat) {
      ReminderRepeat.none   => null,
      ReminderRepeat.daily  => DateTimeComponents.time,
      ReminderRepeat.weekly => DateTimeComponents.dayOfWeekAndTime,
    };
    await _plugin.zonedSchedule(
      _reminderNotifIdOf(r.id),
      _reminderTitle(r.label, r.isAlarm),
      r.isAlarm ? 'Alarm' : 'Reminder',
      tz.TZDateTime.from(r.when, tz.local),
      NotificationDetails(
        android: _reminderAndroidDetails(r.isAlarm),
        iOS: const DarwinNotificationDetails(
            presentAlert: true, presentBadge: true, presentSound: true),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: repeat,
      payload: _reminderPayload(r),
    );
  }

  // Re-fire this reminder 10 minutes from now under a separate id (so a repeating
  // reminder's schedule is left intact). Used by the foreground Snooze action.
  Future<void> _snoozeReminder(int id, String label, bool isAlarm) async {
    if (!_ready) return;
    final when = tz.TZDateTime.now(tz.local).add(const Duration(minutes: kReminderSnoozeMin));
    await _plugin.zonedSchedule(
      _snoozeNotifIdOf(id),
      _reminderTitle(label, isAlarm),
      isAlarm ? 'Alarm (snoozed)' : 'Reminder (snoozed)',
      when,
      NotificationDetails(
        android: _reminderAndroidDetails(isAlarm),
        iOS: const DarwinNotificationDetails(
            presentAlert: true, presentBadge: true, presentSound: true),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: 'rem:${jsonEncode({'id': id, 'label': label, 'isAlarm': isAlarm})}',
    );
  }

  Future<void> cancelReminder(int id) async {
    if (!_ready) return;
    await _plugin.cancel(_reminderNotifIdOf(id));
    await _plugin.cancel(_snoozeNotifIdOf(id));
  }

  /// Re-arm all future reminders/alarms from the saved list (called on launch).
  Future<void> rescheduleReminders(List<Reminder> reminders) async {
    if (!_ready) return;
    for (final r in reminders) {
      await _plugin.cancel(_reminderNotifIdOf(r.id));
      if (!r.isPast) await scheduleReminder(r);
    }
  }

  // ── DTN "Do The Next" — ongoing, music-player-style card ───────────────────

  /// Show/refresh the persistent DTN card. Appears on the lock screen
  /// (visibility public) with Start·Pause·Resume / Done, mirroring the Focus card.
  Future<void> showDtnCard({
    required int taskId,
    required String title,
    required int quadrant,
    required int totalSec,
    DtnTimer? timer,
    bool lockScreen = true,
    bool actions = true,
  }) async {
    if (!_ready) return;
    _dtnTaskId = taskId;
    _dtnReshow = () async {
      final prefs = await SharedPreferences.getInstance();
      final t = DtnTimer.read(prefs);
      await showDtnCard(taskId: taskId, title: title, quadrant: quadrant,
          totalSec: totalSec, timer: t?.taskId == taskId ? t : null,
          lockScreen: lockScreen, actions: actions);
    };
    final card = <String, dynamic>{
      'taskId': taskId, 'title': title, 'quadrant': quadrant,
      'totalSec': totalSec, 'lockScreen': lockScreen, 'actions': actions,
    };
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kDtnCardKey, jsonEncode(card));
    await _postDtnCard(_plugin, card, timer);
  }

  // Last DTN card shown — skipped by task due reminders (the card already covers
  // that task) and re-shown after rescheduleAll's cancelAll().
  int? _dtnTaskId;
  Future<void> Function()? _dtnReshow;

  Future<void> cancelDtn() async {
    if (!_ready) return;
    _dtnTaskId = null;
    _dtnReshow = null;
    await _plugin.cancel(kDtnNotifId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kDtnCardKey);
  }

  Future<void> requestPermission() async {
    if (!_ready) return;
    if (!kIsWeb && Platform.isIOS) {
      await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    }
    if (!kIsWeb && Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
      // Exact alarms use USE_EXACT_ALARM (API 33+) / SCHEDULE_EXACT_ALARM
      // (API 31-32) — both auto-granted, so no runtime exact-alarm prompt needed.
    }
  }

  // ── Detail builders ───────────────────────────────────────────────────────

  NotificationDetails _details(String channelId, {
    bool high = false,
    String? doneAction, // adds a ✓ Done button on Android
    String? iosCategory, // the matching iOS action category
  }) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId, channelId,
          importance: high ? Importance.high : Importance.defaultImportance,
          priority:   high ? Priority.high   : Priority.defaultPriority,
          icon: 'ic_stat_focus',
          actions: doneAction == null ? null : [
            AndroidNotificationAction(doneAction, '✓ Done',
                showsUserInterface: false, cancelNotification: true),
          ],
        ),
        iOS: DarwinNotificationDetails(
            presentAlert: true, presentBadge: true, presentSound: true,
            categoryIdentifier: iosCategory),
      );

  // ── Time helpers ──────────────────────────────────────────────────────────

  /// Next occurrence of HH:mm in local timezone (tomorrow if already past today).
  tz.TZDateTime _nextDaily(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var t = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!t.isAfter(now)) t = t.add(const Duration(days: 1));
    return t;
  }

  /// Next occurrence of HH:mm on a given weekday (1=Mon … 7=Sun).
  tz.TZDateTime _nextWeekday(int weekday, int hour, int minute) {
    var t = _nextDaily(hour, minute);
    while (t.weekday != weekday) {
      t = t.add(const Duration(days: 1));
    }
    return t;
  }

  // ── TASKS ─────────────────────────────────────────────────────────────────

  /// Daily 8:00 — "X tasks due today"
  Future<void> scheduleMorningBriefing(int dueCount) async {
    if (!_ready || dueCount == 0) return;
    await _zonedRepeat(
      1000,
      'Tasks due today',
      '$dueCount ${dueCount == 1 ? 'task needs' : 'tasks need'} your attention',
      _nextDaily(8, 0),
      DateTimeComponents.time,
      _chTasks, high: true,
      payload: KaalRoutes.tasks,
    );
  }

  /// 1 hour before task due date (one-shot per task)
  Future<void> scheduleTaskDueReminder(Task task, {bool checkIn = false}) async {
    if (!_ready || task.dueDate == null) return;
    final remind = task.dueDate!.subtract(const Duration(hours: 1));
    if (!remind.isAfter(DateTime.now())) return;
    await _zonedOnce(
      1100 + (task.id % 100),
      task.title, 'Due in 1 hour',
      tz.TZDateTime.from(remind, tz.local),
      _chTasks, high: true,
      payload: checkIn ? 'task:${task.id}' : '/tasks/taskdetail/${task.id}',
      doneAction: checkIn ? kDtnDone : null,
      iosCategory: checkIn ? _catTask : null,
    );
  }

  /// Daily 9:00 — overdue digest
  Future<void> scheduleOverdueDigest(int overdueCount) async {
    if (!_ready || overdueCount == 0) return;
    await _zonedRepeat(
      1050,
      '⚡ $overdueCount overdue ${overdueCount == 1 ? 'task' : 'tasks'}',
      'Tackle these first before new work piles up',
      _nextDaily(9, 0),
      DateTimeComponents.time,
      _chTasks, high: true,
      payload: '${KaalRoutes.focusList}?f=overdue',
    );
  }

  // ── HABITS ────────────────────────────────────────────────────────────────

  /// Daily 8:00 — habit check-in nudge
  Future<void> scheduleHabitMorningReminder(int count) async {
    if (!_ready || count == 0) return;
    await _zonedRepeat(
      2000,
      '🔥 Track your habits',
      '$count ${count == 1 ? 'habit' : 'habits'} to log today — keep your streak alive',
      _nextDaily(8, 0),
      DateTimeComponents.time,
      _chHabits,
      payload: KaalRoutes.habits,
    );
  }

  /// Daily at the habit's scheduled time, with a ✓ Done button. Ids 2100–2199.
  /// If it's already checked today, the first one fires tomorrow.
  // ponytail: fires every day — weekday filters in frequencyLabel are free text;
  // parse them if users ask for Mon/Wed/Fri-only alerts.
  Future<void> scheduleHabitCheckIn(Habit h) async {
    if (!_ready || h.scheduledTime == null) return;
    var when = _nextDaily(h.scheduledTime! ~/ 60, h.scheduledTime! % 60);
    final c = h.lastCheckedDate;
    final now = DateTime.now();
    final doneToday = c != null &&
        c.year == now.year && c.month == now.month && c.day == now.day;
    if (doneToday && when.day == now.day) when = when.add(const Duration(days: 1));
    await _zonedRepeat(
      2100 + (h.id % 100),
      '${h.emoji} ${h.name}', 'Time for your habit — tap ✓ Done to check in',
      when, DateTimeComponents.time, _chHabits,
      payload: 'habit:${h.id}',
      doneAction: kHabitDone, iosCategory: _catHabit,
    );
  }

  /// Daily 21:00 — streak at risk if habits still unlogged
  Future<void> scheduleStreakAtRisk(int unloggedCount) async {
    if (!_ready || unloggedCount == 0) return;
    await _zonedRepeat(
      2001,
      '⚠️ Streak at risk',
      '$unloggedCount ${unloggedCount == 1 ? 'habit' : 'habits'} still unlogged — 3 hours left',
      _nextDaily(21, 0),
      DateTimeComponents.time,
      _chHabits, high: true,
      payload: KaalRoutes.habits,
    );
  }

  // ── GOALS ─────────────────────────────────────────────────────────────────

  /// Every Friday 18:00 — weekly goal check-in
  Future<void> scheduleWeeklyGoalCheckIn() async {
    if (!_ready) return;
    await _zonedRepeat(
      3000,
      '🎯 Weekly goal check-in',
      'Review your progress and set priorities for next week',
      _nextWeekday(DateTime.friday, 18, 0),
      DateTimeComponents.dayOfWeekAndTime,
      _chGoals,
      payload: KaalRoutes.weeklyReview,
    );
  }

  /// 7 days before goal deadline
  Future<void> scheduleGoalDeadlineWarn7d(Goal goal) async {
    if (!_ready || goal.deadline == null) return;
    final t = goal.deadline!.subtract(const Duration(days: 7));
    if (!t.isAfter(DateTime.now())) return;
    await _zonedOnce(
      3100 + (goal.id % 100),
      '${goal.emoji} Goal deadline in 7 days', goal.title,
      tz.TZDateTime.from(t, tz.local),
      _chGoals,
      payload: '${KaalRoutes.goals}/${goal.id}',
    );
  }

  /// 1 day before goal deadline
  Future<void> scheduleGoalDeadlineWarn1d(Goal goal) async {
    if (!_ready || goal.deadline == null) return;
    final t = goal.deadline!.subtract(const Duration(days: 1));
    if (!t.isAfter(DateTime.now())) return;
    await _zonedOnce(
      3200 + (goal.id % 100),
      '${goal.emoji} Goal deadline tomorrow!', goal.title,
      tz.TZDateTime.from(t, tz.local),
      _chGoals, high: true,
      payload: '${KaalRoutes.goals}/${goal.id}',
    );
  }

  // ── CALENDAR ──────────────────────────────────────────────────────────────

  /// 15 minutes before each calendar event (the "pre" reminder)
  Future<void> scheduleCalendarReminder(CalendarEvent event) async {
    if (!_ready || event.eventDate == null) return;
    final t = event.eventDate!.subtract(const Duration(minutes: 15));
    if (!t.isAfter(DateTime.now())) return;
    await _zonedOnce(
      4000 + (event.id % 100),
      '📅 ${event.title}', 'Starting in 15 minutes',
      tz.TZDateTime.from(t, tz.local),
      _chCalendar, high: true,
      payload: KaalRoutes.cal,
    );
  }

  /// At the event's start time (the "actual" notification) — scheduled when an
  /// invite is accepted, alongside the 15-min pre-reminder.
  Future<void> scheduleEventStart(CalendarEvent event) async {
    if (!_ready || event.eventDate == null) return;
    final t = event.eventDate!;
    if (!t.isAfter(DateTime.now())) return;
    await _zonedOnce(
      4100 + (event.id % 100),
      '📅 ${event.title}', 'Starting now',
      tz.TZDateTime.from(t, tz.local),
      _chCalendar, high: true,
      payload: KaalRoutes.cal,
    );
  }

  // ── INBOX ─────────────────────────────────────────────────────────────────

  /// Daily 8:30 — AI-classified action items digest
  Future<void> scheduleInboxDigest(int actionCount) async {
    if (!_ready || actionCount == 0) return;
    await _zonedRepeat(
      5000,
      '✦ $actionCount inbox ${actionCount == 1 ? 'action' : 'actions'} to review',
      'Kaal AI found items that need your decision',
      _nextDaily(8, 30),
      DateTimeComponents.time,
      _chInbox,
      payload: KaalRoutes.inbox,
    );
  }

  // ── FOCUS ─────────────────────────────────────────────────────────────────

  /// Immediate — called by PomodoroScreen when timer fires
  Future<void> showPomodoroComplete({required bool isBreak}) async {
    if (!_ready) return;
    await _plugin.show(
      6000,
      isBreak ? '▶ Break over — back to focus' : '🍅 Pomodoro complete!',
      isBreak
          ? 'Your break is done. Start the next session.'
          : 'Take a 5-minute break, then keep going.',
      _details(_chFocus, high: true),
      payload: KaalRoutes.pomodoro,
    );
  }

  /// Every Sunday 20:00 — weekly review reminder
  Future<void> scheduleWeeklyReviewReminder() async {
    if (!_ready) return;
    await _zonedRepeat(
      3001,
      '📋 Weekly review time',
      'Reflect on this week and plan the next',
      _nextWeekday(DateTime.sunday, 20, 0),
      DateTimeComponents.dayOfWeekAndTime,
      _chFocus,
      payload: KaalRoutes.weeklyReview,
    );
  }

  // ── Cancel helpers ────────────────────────────────────────────────────────

  Future<void> cancelTaskReminder(int taskId)  => _plugin.cancel(1100 + (taskId % 100));
  Future<void> cancelGoalReminders(int goalId) async {
    await _plugin.cancel(3100 + (goalId % 100));
    await _plugin.cancel(3200 + (goalId % 100));
  }
  Future<void> cancelEventReminder(int eventId) async {
    await _plugin.cancel(4000 + (eventId % 100)); // 15-min pre
    await _plugin.cancel(4100 + (eventId % 100)); // at-start
  }
  Future<void> cancelAll() => _plugin.cancelAll();

  // ── Bulk reschedule — call on app start and after settings changes ─────────

  Future<void> rescheduleAll({
    required List<Task>          tasks,
    required List<Habit>         habits,
    required List<Goal>          goals,
    required List<CalendarEvent> events,
    int inboxActionCount = 0,
    Map<String, bool> notifToggles = const {},
  }) async {
    if (!_ready) return;

    // Cancel stale alarms before rebuilding from current DB state.
    await _plugin.cancelAll();
    await _dtnReshow?.call(); // cancelAll also removed the ongoing DTN card

    final checkIn = notifToggles['notifCheckIn'] ?? false;

    final now      = DateTime.now();
    final today    = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));

    // Tasks
    if (notifToggles['notifTasks'] ?? true) {
      final dueToday = tasks.where((t) =>
          !t.isDone && t.dueDate != null &&
          !t.dueDate!.isBefore(today) && t.dueDate!.isBefore(tomorrow)).length;
      final overdue = tasks.where((t) => !t.isDone && t.isOverdue).length;
      await scheduleMorningBriefing(dueToday);
      await scheduleOverdueDigest(overdue);
      for (final t in tasks.where((t) => !t.isDone)) {
        // The DTN card already carries ✓ Done for its task — don't alert twice.
        if (checkIn && t.id == _dtnTaskId) continue;
        await scheduleTaskDueReminder(t, checkIn: checkIn);
      }
    }

    // Habits
    if (notifToggles['notifHabits'] ?? true) {
      await scheduleHabitMorningReminder(habits.length);
      await scheduleStreakAtRisk(habits.length);
      if (checkIn) {
        for (final h in habits) {
          await scheduleHabitCheckIn(h);
        }
      }
    }

    // Goals
    if (notifToggles['notifGoals'] ?? true) {
      await scheduleWeeklyGoalCheckIn();
      for (final g in goals) {
        await scheduleGoalDeadlineWarn7d(g);
        await scheduleGoalDeadlineWarn1d(g);
      }
    }

    // Calendar
    if (notifToggles['notifCalendar'] ?? true) {
      for (final e in events) {
        await scheduleCalendarReminder(e);
      }
    }

    // Inbox
    if (notifToggles['notifInbox'] ?? true) {
      await scheduleInboxDigest(inboxActionCount);
    }

    // Focus (weekly review Sunday reminder)
    if (notifToggles['notifFocus'] ?? true) {
      await scheduleWeeklyReviewReminder();
    }
  }

  // ── Internal schedule wrappers ────────────────────────────────────────────

  Future<void> _zonedOnce(
    int id, String title, String body, tz.TZDateTime when,
    String channelId, {
    bool high = false,
    String? payload,
    String? doneAction,
    String? iosCategory,
  }) =>
      _plugin.zonedSchedule(
        id, title, body, when,
        _details(channelId, high: high, doneAction: doneAction, iosCategory: iosCategory),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: payload,
      );

  Future<void> _zonedRepeat(
    int id, String title, String body, tz.TZDateTime when,
    DateTimeComponents repeat,
    String channelId, {
    bool high = false,
    String? payload,
    String? doneAction,
    String? iosCategory,
  }) =>
      _plugin.zonedSchedule(
        id, title, body, when,
        _details(channelId, high: high, doneAction: doneAction, iosCategory: iosCategory),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: repeat,
        payload: payload,
      );
}

final notificationServiceProvider =
    Provider<NotificationService>((_) => NotificationService.instance);
