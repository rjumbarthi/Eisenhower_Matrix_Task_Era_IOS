import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/theme/kaal_colors.dart';
import 'package:kaal_app/theme/kaal_motion.dart';
import 'package:kaal_app/theme/kaal_shape.dart';
import 'package:kaal_app/theme/kaal_theme.dart';
import 'package:kaal_app/theme/kaal_type.dart';
import 'package:kaal_app/widgets/kaal_top_bar.dart';

void main() {
  testWidgets('subtitle is one full-width line under the title', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const sub = '12 tasks active · 3 overdue';
    await tester.pumpWidget(MaterialApp(
      home: KaalTheme(
        data: KaalThemeData(colors: KaalColors.dark, type: KaalType(), shape: const KaalShape(),
            motion: const KaalMotion(), mode: KaalThemeMode.dark),
        child: Scaffold(
          body: KaalTopBar(
            title: 'Tasks',
            subtitle: sub,
            leading: const SizedBox(width: 42, height: 42),
            actions: [for (var i = 0; i < 5; i++) const SizedBox(width: 38, height: 38)],
          ),
        ),
      ),
    ));
    expect(tester.getSize(find.text(sub)).height, lessThan(20));
    expect(tester.getTopLeft(find.text(sub)).dx, tester.getTopLeft(find.text('Tasks')).dx);
  });
}
