import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Asks for an App Store / Google Play rating once the user has hit an
/// "aha" milestone — whichever comes first:
///   • 4 tasks completed
///   • 2 habits checked
///   • 1 calendar event / invite created
///
/// Uses the native in-app review sheet (SKStoreReviewController on iOS,
/// Play In-App Review on Android). The OS decides whether the sheet actually
/// appears (Apple caps it at 3×/year; Play has its own quota). After the first
/// milestone we re-ask on the next qualifying action every 30 days, until the
/// user reviews (the stores stop showing it once they have). Never gated behind
/// a "do you like us?" pre-prompt — both stores forbid that.
///
/// Static + SharedPreferences so the DAO layer can call it without Riverpod.
class ReviewPromptService {
  ReviewPromptService._();

  static const _kTasks = 'review.tasksDone';
  static const _kHabits = 'review.habitsChecked';
  static const _kEvents = 'review.eventsCreated';
  static const _kLastAsked = 'review.lastAskedMs';
  static const cooldown = Duration(days: 30);

  static const tasksThreshold = 4;
  static const habitsThreshold = 2;
  static const eventsThreshold = 1;

  static bool get _supported => !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  static Future<void> onTaskCompleted() => _bump(_kTasks);
  static Future<void> onHabitChecked() => _bump(_kHabits);
  static Future<void> onEventCreated() => _bump(_kEvents);

  static Future<void> _bump(String key) async {
    if (!_supported) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(key, (prefs.getInt(key) ?? 0) + 1);

      // Re-ask at most once every 30 days until the user reviews. We can't
      // detect a review (neither store exposes it), but both stores silently
      // suppress the sheet for users who already rated — so "monthly until
      // reviewed" is the effective behaviour.
      final last = prefs.getInt(_kLastAsked);
      if (last != null &&
          DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(last)) < cooldown) {
        return;
      }

      final hit = (prefs.getInt(_kTasks) ?? 0) >= tasksThreshold ||
          (prefs.getInt(_kHabits) ?? 0) >= habitsThreshold ||
          (prefs.getInt(_kEvents) ?? 0) >= eventsThreshold;
      if (!hit) return;

      final review = InAppReview.instance;
      if (!await review.isAvailable()) return;
      // Stamp first so a fast second tap can't double-request.
      await prefs.setInt(_kLastAsked, DateTime.now().millisecondsSinceEpoch);
      // Let the check/complete animation + any snackbar settle first.
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      await review.requestReview();
    } catch (e) {
      debugPrint('ReviewPromptService: $e');
    }
  }
}
