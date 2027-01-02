import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../routing/routes.dart';
import '../../services/analytics_service.dart';
import '../../settings/app_launch_prefs.dart';
import '../../settings/prefs_provider.dart';
import '../../data/providers/database_provider.dart';
import '../../widgets/guided_tour.dart';
import '../../widgets/wallpaper_background.dart';

// First run has no questions page: the guided tour is the onboarding. This
// route starts the tour, and completes onboarding when the tour comes back.
class OnboardScreen extends ConsumerStatefulWidget {
  const OnboardScreen({super.key});

  @override
  ConsumerState<OnboardScreen> createState() => _OnboardScreenState();
}

class _OnboardScreenState extends ConsumerState<OnboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final prefs = ref.read(sharedPreferencesProvider);
      if (tourSeen(prefs)) {
        _complete();
      } else {
        showFirstRunTour(context, prefs, next: KaalRoutes.onboard);
      }
    });
  }

  Future<void> _complete() async {
    await AppLaunchPrefs.completeOnboarding(ref.read(sharedPreferencesProvider));
    AnalyticsService.instance.capture('onboard_completed');
    final isNew = (await ref.read(appDatabaseProvider).tasksDao.watchAll().first).isEmpty;
    if (!mounted) return;
    final router = GoRouter.of(context);
    router.go(KaalRoutes.tasks);
    // Let a new user see Tasks, then ask for their first one.
    if (isNew) {
      Future.delayed(const Duration(milliseconds: 800), () => router.push(KaalRoutes.firstTask));
    }
  }

  @override
  Widget build(BuildContext context) => const WallpaperBackground();
}
