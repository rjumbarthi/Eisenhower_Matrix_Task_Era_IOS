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
  HabitCategory('walk', 'fitness', 'Walking', '🚶', 8, fitnessChallenge: true, minMinutes: 30),
  HabitCategory('run', 'fitness', 'Outdoor run', '🏃', 10, fitnessChallenge: true, minMinutes: 20),
  HabitCategory('jog', 'fitness', 'Jogging', '🏃', 10, fitnessChallenge: true, minMinutes: 20),
  HabitCategory('cycle', 'fitness', 'Cycling', '🚴', 8, fitnessChallenge: true, minMinutes: 20),
  HabitCategory('yoga', 'fitness', 'Yoga', '🧘', 6, fitnessChallenge: true, minMinutes: 20),
  HabitCategory('stretch', 'fitness', 'Stretching', '🤸', 4),
  HabitCategory('strength', 'fitness', 'Strength training', '💪', 10, fitnessChallenge: true),
  HabitCategory('gym', 'fitness', 'Gym workout', '🏋️', 10, fitnessChallenge: true),
  HabitCategory('read', 'learning', 'Reading', '📚', 5, minMinutes: 20),
  HabitCategory('study', 'learning', 'Studying', '📖', 8, minMinutes: 30),
  HabitCategory('skill', 'learning', 'Learning a skill', '🎯', 8, minMinutes: 30),
  HabitCategory('language', 'learning', 'Language practice', '🗣️', 8, minMinutes: 30),
  HabitCategory('prof_dev', 'learning', 'Professional development', '💼', 8, minMinutes: 30),
  HabitCategory('meditate', 'wellbeing', 'Meditation', '🧘', 4, minMinutes: 10),
  HabitCategory('journal', 'wellbeing', 'Journaling', '✍️', 4),
  HabitCategory('sleep', 'wellbeing', 'Sleep routine', '😴', 4),
  HabitCategory('routine', 'wellbeing', 'Healthy routine', '🌿', 4),
  HabitCategory('morning_plan', 'productivity', 'Morning planning', '🌅', 5),
  HabitCategory('deep_work', 'productivity', 'Deep work', '🧠', 5),
  HabitCategory('weekly_plan', 'productivity', 'Weekly planning', '🗓️', 5),
  HabitCategory('other', 'other', 'Other', '•', 10),
];

/// Uncategorised habits keep the original 10 XP rule.
HabitCategory habitCategory(String? id) =>
    kHabitCategories.firstWhere((c) => c.id == id, orElse: () => kHabitCategories.last);
