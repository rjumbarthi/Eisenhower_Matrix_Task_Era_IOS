/// Streaks and progress bars, worked out from a habit's log.
/// [log] maps a local day to true (done) or false (skipped: protects a streak).
typedef HabitDays = Map<DateTime, bool>;

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime _before(DateTime d, [int n = 1]) => DateTime(d.year, d.month, d.day - n);

const _weekdays = {'Mon': 1, 'Tue': 2, 'Wed': 3, 'Thu': 4, 'Fri': 5, 'Sat': 6, 'Sun': 7};

/// The weekdays a habit is due on, from its frequency label. Anything not
/// recognised is daily.
Set<int> habitWeekdays(String label) {
  if (label.startsWith('Weekdays')) return {1, 2, 3, 4, 5};
  if (label.startsWith('Weekends')) return {6, 7};
  final named = {
    for (final p in label.split('·'))
      if (_weekdays[p.trim()] case final d?) d,
  };
  return named.isEmpty ? {1, 2, 3, 4, 5, 6, 7} : named;
}

/// Done days up to today with no due day missed. Today is not missed until it
/// ends. A weekly habit needs one check-in every seven days.
int habitStreak(HabitDays log, String frequency, DateTime now) {
  if (log.isEmpty) return 0;
  final first = log.keys.reduce((a, b) => a.isBefore(b) ? a : b);
  final weekly = frequency.startsWith('Weekly');
  final due = habitWeekdays(frequency);
  final today = dayOf(now);
  var streak = 0, idle = 0;
  for (var d = today; !d.isBefore(first); d = _before(d)) {
    final entry = log[d];
    if (entry != null) {
      if (entry) streak++;
      idle = 0;
    } else if (d != today) {
      if (weekly ? ++idle >= 7 : due.contains(d.weekday)) break;
    }
  }
  return streak;
}

/// Longest [habitStreak] there has ever been.
int longestHabitStreak(HabitDays log, String frequency) {
  var best = 0;
  for (final d in log.keys) {
    final upTo = {for (final e in log.entries) if (!e.key.isAfter(d)) e.key: e.value};
    final n = habitStreak(upTo, frequency, d);
    if (n > best) best = n;
  }
  return best;
}

const habitBarsPerRow = 23;
const habitBarsMax = habitBarsPerRow * 3;

/// One entry per day since the first log, oldest first, today last; only the
/// latest [habitBarsMax]. 0 missed, 1 done, 2 skipped.
List<int> habitBars(HabitDays log, DateTime now) {
  final today = dayOf(now);
  final days = log.keys.where((d) => !d.isAfter(today));
  if (days.isEmpty) return const [];
  final first = days.reduce((a, b) => a.isBefore(b) ? a : b);
  final out = <int>[];
  for (var d = today; !d.isBefore(first) && out.length < habitBarsMax; d = _before(d)) {
    out.add(switch (log[d]) { null => 0, true => 1, false => 2 });
  }
  return out.reversed.toList();
}
