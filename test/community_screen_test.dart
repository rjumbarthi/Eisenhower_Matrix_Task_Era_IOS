import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/data/providers/community_provider.dart';
import 'package:kaal_app/l10n/app_l10n.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/screens/profile/community_screen.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:kaal_app/theme/kaal_colors.dart';
import 'package:kaal_app/theme/kaal_motion.dart';
import 'package:kaal_app/theme/kaal_shape.dart';
import 'package:kaal_app/theme/kaal_theme.dart';
import 'package:kaal_app/theme/kaal_type.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> pump(WidgetTester t, List<CommunityPost>? posts) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await t.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      communityFeedProvider.overrideWith((_) async => posts),
      myPseudonymProvider.overrideWith((_) async => posts == null ? null : 'Runner-1234'),
    ],
    child: MaterialApp(
      builder: (_, child) => AppL10n(
        strings: const AppStrings(0),
        child: KaalTheme(
          data: KaalThemeData(colors: KaalColors.dark, type: KaalType(), shape: const KaalShape(),
              motion: const KaalMotion(), mode: KaalThemeMode.dark),
          child: child!,
        ),
      ),
      home: const Scaffold(body: CommunityScreen()),
    ),
  ));
  await t.pump();
  await t.pump();
}

final challenge = CommunityPost(id: 'p1', kind: 'challenge', pseudonym: 'Walker-0042',
    at: DateTime(2026, 12, 9), challenge: 'fitness', units: 4, rpEarned: 15);
final claim = CommunityPost(id: 'p2', kind: 'claim', pseudonym: 'Runner-1234', at: DateTime(2026, 12, 10),
    isMine: true, offerType: 'sponsored', offerTitle: 'Yoga mat', merchantName: 'Shop',
    disclosure: 'Sponsored by Shop', rpCost: 120, claimStatus: 'claimed');

void main() {
  testWidgets('signed out', (t) async {
    await pump(t, null);
    expect(find.text('Sign in to see the community.'), findsOneWidget);
  });

  testWidgets('empty feed', (t) async {
    await pump(t, const []);
    expect(find.text('No shared rewards yet. Share one from a reward or challenge.'), findsOneWidget);
    expect(find.text('You appear as Runner-1234'), findsOneWidget);
  });

  testWidgets('posts show real fields; a claimed code is never "Delivered"', (t) async {
    await pump(t, [claim, challenge]);
    expect(find.text('Walker-0042'), findsOneWidget);
    expect(find.textContaining('4 days'), findsOneWidget);
    expect(find.textContaining('15 coins'), findsOneWidget);
    expect(find.text('Sponsored · Shop · Code issued'), findsOneWidget);
    expect(find.text('Sponsored by Shop'), findsOneWidget);
    expect(find.text('Delivered'), findsNothing);
  });

  testWidgets('own post offers Hide, not Report or Block', (t) async {
    await pump(t, [claim]);
    await t.tap(find.textContaining('Yoga mat'));
    await t.pumpAndSettle();
    expect(find.text('Hide this post'), findsOneWidget);
    expect(find.text('Report this post'), findsNothing);
  });

  testWidgets("someone else's post offers Report and Block", (t) async {
    await pump(t, [challenge]);
    await t.tap(find.textContaining('4 days'));
    await t.pumpAndSettle();
    expect(find.text('Report this post'), findsOneWidget);
    expect(find.text('Block Walker-0042'), findsOneWidget);
    expect(find.text('Hide this post'), findsNothing);
  });
}
