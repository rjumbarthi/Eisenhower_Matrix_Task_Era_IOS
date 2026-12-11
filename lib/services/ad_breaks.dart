import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers/database_provider.dart';
import '../data/providers/tasks_provider.dart';
import 'ad_service.dart';

/// Free-plan interstitials only at natural breaks (never mid-task, never on a tab
/// switch): when a focus session ends, or when the last open task is finished.
/// AdService adds the rest: Free plan only, none on day one, a 2-hour gap, consent first.
final _sessionCountProvider = StreamProvider<int>((ref) =>
    ref.watch(appDatabaseProvider).focusDao.watchSessionsInRange(DateTime(2000), DateTime(2200))
        .map((rows) => rows.length));

final _listItemsProvider = StreamProvider((ref) => ref.watch(appDatabaseProvider).listsDao.watchAllItems());

final adBreaksProvider = Provider<void>((ref) {
  void breakNow() => Future.delayed(const Duration(milliseconds: 1200), AdService.instance.maybeShowInterstitial);

  // The first emission is the existing data, not a new session.
  ref.listen<AsyncValue<int>>(_sessionCountProvider, (prev, next) {
    final a = prev?.valueOrNull, b = next.valueOrNull;
    if (a != null && b != null && b > a) breakNow();
  });
  // A custom list whose last open item was just ticked.
  ref.listen(_listItemsProvider, (prev, next) {
    Map<int, int> open(List items) {
      final m = <int, int>{};
      for (final i in items) { m[i.listId] = (m[i.listId] ?? 0) + (i.isDone ? 0 : 1); }
      return m;
    }
    final a = prev?.valueOrNull, b = next.valueOrNull;
    if (a == null || b == null) return;
    final before = open(a), after = open(b);
    if (after.entries.any((e) => e.value == 0 && (before[e.key] ?? 0) > 0)) breakNow();
  });
  ref.listen(allTasksProvider, (prev, next) {
    int open(List l) => l.where((t) => !t.isDone).length;
    final a = prev?.valueOrNull, b = next.valueOrNull;
    if (a != null && b != null && open(a) > 0 && open(b) == 0 && b.isNotEmpty) breakNow();
  });
});
