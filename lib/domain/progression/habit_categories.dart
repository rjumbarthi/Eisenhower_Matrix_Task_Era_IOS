/// Habit categories — mirrors `public.habit_categories` (migration 016) so
/// the picker, eligibility text and signed-out XP work offline. The server
/// table is authoritative for real XP / RP.
///
/// ponytail: static copy; fetch `habit_categories` when online if values
/// start changing without an app release.
class HabitCategory {
  final String id, group, label, emoji;
  final int xp;
  /// Counts toward the weekly fitness / 30-day RP challenges (migration 017).
  final bool fitnessChallenge;
  /// Planned minutes a habit needs to qualify for the challenge (null = any).
  final int? minMinutes;
  const HabitCategory(this.id, this.group, this.label, this.emoji, this.xp,
      {this.fitnessChallenge = false, this.minMinutes});

  /// Whether a habit with [plannedMinutes] counts toward the fitness challenge.
  bool qualifies(int? plannedMinutes) =>
      fitnessChallenge && (minMinutes == null || (plannedMinutes ?? 0) >= minMinutes!);
}

const kHabitCategories = [
  HabitCategory('walk', 'fitness', 'Walking', '🚶', 5, fitnessChallenge: true, minMinutes: 30),
  HabitCategory('run', 'fitness', 'Outdoor run', '🏃', 5, fitnessChallenge: true, minMinutes: 20),
  HabitCategory('jog', 'fitness', 'Jogging', '🏃', 5, fitnessChallenge: true, minMinutes: 20),
  HabitCategory('cycle', 'fitness', 'Cycling', '🚴', 5, fitnessChallenge: true, minMinutes: 20),
  HabitCategory('yoga', 'fitness', 'Yoga', '🧘', 5, fitnessChallenge: true, minMinutes: 20),
  HabitCategory('stretch', 'fitness', 'Stretching', '🤸', 5),
  HabitCategory('strength', 'fitness', 'Strength training', '💪', 5, fitnessChallenge: true),
  HabitCategory('gym', 'fitness', 'Gym workout', '🏋️', 5, fitnessChallenge: true),
  HabitCategory('read', 'learning', 'Reading', '📚', 5, minMinutes: 20),
  HabitCategory('study', 'learning', 'Studying', '📖', 5, minMinutes: 30),
  HabitCategory('skill', 'learning', 'Learning a skill', '🎯', 5, minMinutes: 30),
  HabitCategory('language', 'learning', 'Language practice', '🗣️', 5, minMinutes: 30),
  HabitCategory('prof_dev', 'learning', 'Professional development', '💼', 5, minMinutes: 30),
  HabitCategory('meditate', 'wellbeing', 'Meditation', '🧘', 5, minMinutes: 10),
  HabitCategory('journal', 'wellbeing', 'Journaling', '✍️', 5),
  HabitCategory('sleep', 'wellbeing', 'Sleep routine', '😴', 5),
  HabitCategory('routine', 'wellbeing', 'Healthy routine', '🌿', 5),
  HabitCategory('morning_plan', 'productivity', 'Morning planning', '🌅', 5),
  HabitCategory('deep_work', 'productivity', 'Deep work', '🧠', 5),
  HabitCategory('weekly_plan', 'productivity', 'Weekly planning', '🗓️', 5),
  HabitCategory('other', 'other', 'Other', '•', 5),
];

/// Uncategorised habits pay the same flat 5 Coins.
HabitCategory habitCategory(String? id) =>
    kHabitCategories.firstWhere((c) => c.id == id, orElse: () => kHabitCategories.last);
