import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/theme/kaal_theme.dart';
import 'package:kaal_app/widgets/add_back_button.dart';
import 'package:kaal_app/widgets/kaal_toggle.dart';

void main() {
  testWidgets('icon buttons and switches are described to screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      home: KaalTheme(
        data: KaalThemeData.fromMode(KaalThemeMode.dark),
        child: Column(children: [
          AddBackButton(onTap: () {}),
          KaalToggle(value: true, onChanged: (_) {}),
        ]),
      ),
    ));
    expect(
      tester.getSemantics(find.byType(AddBackButton)),
      matchesSemantics(label: 'Back', isButton: true, isImage: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.byType(KaalToggle)),
      matchesSemantics(hasToggledState: true, isToggled: true, hasTapAction: true),
    );
    handle.dispose();
  });
}
