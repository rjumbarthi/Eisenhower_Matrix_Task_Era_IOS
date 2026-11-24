import 'package:flutter/widgets.dart';
import 'app_strings.dart';

class AppL10n extends InheritedWidget {
  final AppStrings strings;

  const AppL10n({super.key, required this.strings, required super.child});

  static AppStrings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppL10n>()!.strings;

  @override
  bool updateShouldNotify(AppL10n old) => strings.langIdx != old.strings.langIdx;
}

// `context.tr('English text')` — translated UI string, English fallback.
extension TrContext on BuildContext {
  String tr(String en) => AppL10n.of(this).tr(en);
}
