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

final adBreaksProvider = Provider<void>((ref) {
  void breakNow() => Future.delayed(const Duration(milliseconds: 1200), AdService.instance.maybeShowInterstitial);

  // The first emission is the existing data, not a new session.
  ref.listen<AsyncValue<int>>(_sessionCountProvider, (prev, next) {
    final a = prev?.valueOrNull, b = next.valueOrNull;
    if (a != null && b != null && b > a) breakNow();
  });
  ref.listen(allTasksProvider, (prev, next) {
    int open(List l) => l.where((t) => !t.isDone).length;
    final a = prev?.valueOrNull, b = next.valueOrNull;
    if (a != null && b != null && open(a) > 0 && open(b) == 0 && b.isNotEmpty) breakNow();
  });
});
