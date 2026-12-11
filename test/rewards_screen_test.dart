import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/data/providers/ai_access_provider.dart' show isProProvider;
import 'package:kaal_app/data/providers/rewards_provider.dart';
import 'package:kaal_app/data/providers/xp_provider.dart';
import 'package:kaal_app/l10n/app_l10n.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/screens/profile/rewards_screen.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:kaal_app/theme/kaal_colors.dart';
import 'package:kaal_app/theme/kaal_motion.dart';
import 'package:kaal_app/theme/kaal_shape.dart';
import 'package:kaal_app/theme/kaal_theme.dart';
import 'package:kaal_app/theme/kaal_type.dart';
import 'package:shared_preferences/shared_preferences.dart';

final offer = Offer(id: 'o1', title: 'Running shoes', merchant: 'Shop', discount: '20% off',
    rpCost: 300, validTo: DateTime(2027));

Future<void> pump(WidgetTester t, {required AsyncValue<List<Offer>> offers,
    List<Redemption> mine = const [], List<RpEntry> history = const [], int rp = 0,
    Map<String, (String, List<String>)> cats = const {}, Set<String> habitCats = const {}, bool pro = false}) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await t.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      offersProvider.overrideWith((_) => offers.when(
          data: (d) => Future.value(d), loading: () => Future.any([]), error: (e, s) => Future.error(e, s))),
      myRedemptionsProvider.overrideWith((_) async => mine),
      rpHistoryProvider.overrideWith((_) async => history),
      offerCategoriesProvider.overrideWith((_) async => cats),
      myHabitCategoriesProvider.overrideWithValue(habitCats),
      totalXpProvider.overrideWith((_) => Stream.value(rp)),
      isProProvider.overrideWithValue(pro),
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
      home: const Scaffold(body: RewardsScreen()),
    ),
  ));
  await t.pump();
  await t.pump();
}

void main() {
  testWidgets('empty catalog', (t) async {
    await pump(t, offers: const AsyncData([]));
    expect(find.text('No rewards available yet. Keep earning — your points are saved until they arrive.'), findsOneWidget);
  });

  testWidgets('error', (t) async {
    await pump(t, offers: AsyncError(Exception('x'), StackTrace.empty));
    expect(find.text("Couldn't load rewards"), findsOneWidget);
  });

  testWidgets('offers, balance and own codes', (t) async {
    await pump(t, offers: AsyncData([offer]), rp: 450, pro: true,
        mine: [Redemption(offerTitle: 'Old deal', code: 'ABC-123', rpCost: 100, at: DateTime(2026))]);
    expect(find.text('450 coins to spend'), findsOneWidget);
    expect(find.text('Running shoes'), findsOneWidget);
    expect(find.text('300 coins'), findsOneWidget);
    expect(find.text('ABC-123'), findsOneWidget);
  });

  testWidgets('Challenge bonuses list earned and spent points', (t) async {
    await pump(t, offers: AsyncData([offer]), rp: 0, history: [
      RpEntry(delta: -300, reason: 'redemption', at: DateTime(2026, 12, 9)),
      RpEntry(delta: 100, reason: 'streak milestone', ruleId: 'streak_7', at: DateTime(2026, 12, 1)),
    ]);
    expect(find.text('CHALLENGE BONUSES'), findsOneWidget);
    expect(find.text('7-day habit streak'), findsOneWidget);
    expect(find.text('+100 coins'), findsOneWidget);
    expect(find.text('Redeemed'), findsOneWidget);
    expect(find.text('−300 coins'), findsOneWidget);
  });

  testWidgets('no history, no section', (t) async {
    await pump(t, offers: AsyncData([offer]));
    expect(find.text('CHALLENGE BONUSES'), findsNothing);
  });

  testWidgets('Pro: tapping an offer opens the redeem sheet', (t) async {
    await pump(t, offers: AsyncData([offer]), rp: 450, pro: true);
    await t.tap(find.text('Running shoes'));
    await t.pumpAndSettle();
    expect(find.text('Redeem'), findsOneWidget);
  });

  testWidgets('Basic: the sheet asks to upgrade instead of claiming', (t) async {
    await pump(t, offers: AsyncData([offer]), rp: 450);
    await t.tap(find.text('Running shoes'));
    await t.pumpAndSettle();
    expect(find.text('Upgrade to Pro to claim'), findsOneWidget);
    expect(find.text('Redeem'), findsNothing);
  });

  testWidgets('affiliate deal shows a partner pill and Open deal', (t) async {
    final deal = Offer(id: 'o2', title: 'Gym pass', merchant: 'Gym', discount: '15% off',
        rpCost: 1, validTo: DateTime(2027), isAffiliate: true);
    await pump(t, offers: AsyncData([deal]), pro: true);
    expect(find.text('Partner deal'), findsOneWidget);
    await t.tap(find.text('Gym pass'));
    await t.pumpAndSettle();
    expect(find.text('Open deal'), findsOneWidget);
    expect(find.text('Redeem'), findsNothing);
  });

  testWidgets('Basic: offers show locked, partner deals ask to upgrade', (t) async {
    final deal = Offer(id: 'o2', title: 'Gym pass', merchant: 'Gym', discount: '15% off',
        rpCost: 1, validTo: DateTime(2027), isAffiliate: true);
    await pump(t, offers: AsyncData([offer, deal]), rp: 450);
    expect(find.text('🔒 PRO'), findsNWidgets(2));
    expect(find.text('300 coins'), findsNothing);
    await t.tap(find.text('Gym pass'));
    await t.pumpAndSettle();
    expect(find.text('Upgrade to Pro to open'), findsOneWidget);
    expect(find.text('Open deal'), findsNothing);
  });

  test('idempotency keys are unique and server-valid length', () {
    final a = newIdempotencyKey(), b = newIdempotencyKey();
    expect(a, isNot(b));
    expect(a.length, inInclusiveRange(8, 100));
  });

  testWidgets('a discount never shows "Free"; only a funded claim at 0 does', (t) async {
    final discount = Offer(id: 'd', title: 'Mat', merchant: 'Shop', discount: '100% off', rpCost: 50,
        validTo: DateTime(2027), userPrice: 0, currency: 'INR');
    await pump(t, offers: AsyncData([discount]));
    expect(find.textContaining('Free'), findsNothing);
    expect(find.text('Discount · Shop · 100% off'), findsOneWidget);
  });

  testWidgets('a funded claim at 0 shows "Free"', (t) async {
    final claim = Offer(id: 'c', title: 'Bottle', merchant: 'Shop', discount: 'Funded', rpCost: 50,
        validTo: DateTime(2027), type: 'funded_claim', userPrice: 0, currency: 'INR');
    await pump(t, offers: AsyncData([claim]));
    expect(find.text('Funded claim · Shop · Free'), findsOneWidget);
  });

  testWidgets('"For your habits" shows matching offers within a week of reach', (t) async {
    final near = Offer(id: 'n', title: 'Socks', merchant: 'Shop', discount: '10% off', rpCost: 30,
        validTo: DateTime(2027), category: 'walking_running');
    final far = Offer(id: 'f', title: 'Watch', merchant: 'Shop', discount: '5% off', rpCost: 900,
        validTo: DateTime(2027), category: 'walking_running');
    const cats = {'walking_running': ('Walking & running', ['walk', 'run'])};
    await pump(t, offers: AsyncData([near, far]), rp: 10, cats: cats, habitCats: {'walk'});
    expect(find.text('FOR YOUR HABITS'), findsOneWidget);
    expect(find.text('Socks'), findsNWidgets(2)); // in the row and in the full list
    expect(find.text('Watch'), findsOneWidget);
  });

  testWidgets('no "For your habits" when no habit matches', (t) async {
    final near = Offer(id: 'n', title: 'Socks', merchant: 'Shop', discount: '10% off', rpCost: 30,
        validTo: DateTime(2027), category: 'walking_running');
    await pump(t, offers: AsyncData([near]), rp: 10,
        cats: const {'walking_running': ('Walking & running', ['walk', 'run'])}, habitCats: {'read'});
    expect(find.text('FOR YOUR HABITS'), findsNothing);
  });

  testWidgets('first-timers see how it works; it goes away after a redemption', (t) async {
    await pump(t, offers: const AsyncData([]));
    expect(find.text('HOW IT WORKS'), findsOneWidget);
    expect(find.textContaining('Coins are never cash.'), findsOneWidget);
  });

  testWidgets('no explainer once something was redeemed', (t) async {
    await pump(t, offers: const AsyncData([]),
        mine: [Redemption(offerTitle: 'Mat', code: 'ABC', rpCost: 10, at: DateTime(2026, 12, 1))]);
    expect(find.text('HOW IT WORKS'), findsNothing);
  });
}
