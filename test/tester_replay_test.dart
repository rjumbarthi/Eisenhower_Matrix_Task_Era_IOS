import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/settings/app_launch_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a new tester build replays slides and onboarding, once', () async {
    SharedPreferences.setMockInitialValues({'kaal.introSeen': true, 'kaal.onboardingDone': true, 'kaal.skipAuth': true});
    final p = await SharedPreferences.getInstance();

    await AppLaunchPrefs.replayFirstRunOnNewBuild(p, '1.0.9+70');
    expect(AppLaunchPrefs.onboardingDone(p), isFalse);
    expect(AppLaunchPrefs.firstRunRoute(p), '/intro');
    expect(AppLaunchPrefs.skipAuth(p), isTrue); // sign-in choice is kept

    await AppLaunchPrefs.markIntroSeen(p);
    await AppLaunchPrefs.completeOnboarding(p);
    await AppLaunchPrefs.replayFirstRunOnNewBuild(p, '1.0.9+70'); // same build, next launch
    expect(AppLaunchPrefs.onboardingDone(p), isTrue);
  });
}
