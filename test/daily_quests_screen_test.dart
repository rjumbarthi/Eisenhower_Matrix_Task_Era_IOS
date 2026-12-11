import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/data/providers/quests_provider.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kaal_app/domain/quests/daily_quests.dart';
import 'package:kaal_app/l10n/app_l10n.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/screens/focus/daily_quests_screen.dart';
import 'package:kaal_app/theme/kaal_colors.dart';
import 'package:kaal_app/theme/kaal_motion.dart';
import 'package:kaal_app/theme/kaal_shape.dart';
import 'package:kaal_app/theme/kaal_theme.dart';
import 'package:kaal_app/theme/kaal_type.dart';

const quests = [
  Quest(kind: QuestKind.q2Task, subject: 'Write the plan', minutes: 40, xp: 15, progress: 1, taskId: 1, quadrant: 2),
  Quest(kind: QuestKind.focus, subject: '', minutes: 25, xp: 25, progress: 0.4),
];

Future<void> pump(WidgetTester tester, AsyncValue<List<Quest>> value, {bool pro = true}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(pro
      ? {'kaal.proEntitlement': jsonEncode({'status': 'active', 'willRenew': true, 'plan': 'pro'})}
      : {});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      dailyQuestsProvider.overrideWithValue(value),
      sharedPreferencesProvider.overrideWithValue(prefs),
    ],
    child: MaterialApp(
      builder: (_, child) => AppL10n(
        strings: const AppStrings(0),
        child: KaalTheme(
          data: KaalThemeData(
              colors: KaalColors.dark, type: KaalType(), shape: const KaalShape(),
              motion: const KaalMotion(), mode: KaalThemeMode.dark),
          child: child!,
        ),
      ),
      home: const Scaffold(body: DailyQuestsScreen()),
    ),
  ));
}

void main() {
  testWidgets('loading', (t) async {
    await pump(t, const AsyncLoading());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('error', (t) async {
    await pump(t, AsyncError(Exception('x'), StackTrace.empty));
    expect(find.text("Couldn't load quests"), findsOneWidget);
  });

  testWidgets('empty', (t) async {
    await pump(t, const AsyncData([]));
    expect(find.text('Add a task or habit to get quests'), findsOneWidget);
  });

  testWidgets('lists quests with status, duration, XP and daily progress', (t) async {
    await pump(t, const AsyncData(quests));
    expect(t.takeException(), isNull);
    expect(find.text('1 of 2 done'), findsOneWidget);
    expect(find.text('1/2'), findsOneWidget);
    expect(find.text('40 coins available today'), findsOneWidget);
    expect(find.text('Finish your top Q2 task'), findsOneWidget);
    expect(find.text('Write the plan'), findsOneWidget);
    expect(find.text('+15 coins'), findsOneWidget);
    expect(find.text('40 min'), findsOneWidget);
    expect(find.text('10 of 25 min so far'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget); // only the done quest
  });

  testWidgets('Free and Basic see quests without coin amounts', (t) async {
    await pump(t, const AsyncData(quests), pro: false);
    expect(t.takeException(), isNull);
    expect(find.text('Write the plan'), findsOneWidget);
    expect(find.textContaining('coins'), findsNothing);
  });

  testWidgets('tapping a quest opens its details', (t) async {
    await pump(t, const AsyncData(quests));
    await t.tap(find.text('Focus for 25 minutes'));
    await t.pumpAndSettle();
    expect(find.text('One uninterrupted block of deep work.'), findsOneWidget);
    expect(find.text('Start focus'), findsOneWidget);
  });
}
