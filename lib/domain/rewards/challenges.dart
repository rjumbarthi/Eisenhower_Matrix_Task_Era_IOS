/// RP challenges — mirrors `public.rp_rules` (migration 017) for progress
/// display and the "How rewards work" screen. The server alone awards RP.
///
/// ponytail: static copy of the pilot values; read `rp_rules` if they start
/// changing without an app release.
class ChallengeTier {
  final int threshold, points;
  const ChallengeTier(this.threshold, this.points);
}

class Challenge {
  final String id, title;
  /// Period length in days (7 = Monday-based week, 30 = rolling window).
  final int days;
  final List<ChallengeTier> tiers;
  const Challenge(this.id, this.title, this.days, this.tiers);
  int get maxPoints => tiers.last.points;
}

const kChallenges = [
  Challenge('fitness', 'Weekly fitness challenge', 7,
      [ChallengeTier(3, 10), ChallengeTier(4, 15), ChallengeTier(5, 20)]),
  Challenge('tasks', 'Weekly priority-task challenge', 7, [ChallengeTier(3, 5), ChallengeTier(5, 10)]),
  Challenge('any', '30-day active days challenge', 30, [ChallengeTier(12, 40)]),
];

Challenge challengeById(String id) => kChallenges.firstWhere((c) => c.id == id);

/// One qualifying action recorded by the server (`rp_units`).
class RpUnit {
  final String challenge; // 'fitness' | 'tasks'
  final DateTime day;     // local calendar date
  const RpUnit(this.challenge, this.day);
}

class ChallengeProgress {
  final Challenge challenge;
  final int count;
  const ChallengeProgress(this.challenge, this.count);

  /// Highest tier reached (its points are what this period pays in total).
  ChallengeTier? get reached => challenge.tiers.where((t) => count >= t.threshold).lastOrNull;
  ChallengeTier? get next => challenge.tiers.where((t) => count < t.threshold).firstOrNull;
}

DateTime _date(DateTime d) => DateTime(d.year, d.month, d.day);

/// Progress for all three challenges on [today], same windows as the server:
/// ISO week (Mon–Sun) for weekly ones; for the 30-day one, consecutive
/// 30-day windows anchored on the first unit ever.
List<ChallengeProgress> challengeProgress(List<RpUnit> units, DateTime today) {
  final t = _date(today);
  final monday = t.subtract(Duration(days: t.weekday - 1));
  final sunday = monday.add(const Duration(days: 6));
  int weekly(String id) => units
      .where((u) => u.challenge == id && !_date(u.day).isBefore(monday) && !_date(u.day).isAfter(sunday))
      .length;

  var active = 0;
  if (units.isNotEmpty) {
    final first = units.map((u) => _date(u.day)).reduce((a, b) => a.isBefore(b) ? a : b);
    final elapsed = t.difference(first).inDays;
    final start = first.add(Duration(days: elapsed < 0 ? 0 : elapsed ~/ 30 * 30));
    final end = start.add(const Duration(days: 29));
    active = units
        .map((u) => _date(u.day))
        .where((d) => !d.isBefore(start) && !d.isAfter(end))
        .toSet()
        .length;
  }
  return [
    ChallengeProgress(kChallenges[0], weekly('fitness')),
    ChallengeProgress(kChallenges[1], weekly('tasks')),
    ChallengeProgress(kChallenges[2], active),
  ];
}
