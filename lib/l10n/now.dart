// Translation and dates for code with no BuildContext: static formatters,
// notifications, background work. KaalApp keeps [nowStrings] and
// Intl.defaultLocale in step with the chosen language.
import 'package:intl/intl.dart';

import 'app_strings.dart';

AppStrings nowStrings = const AppStrings(0);

String trNow(String en) => nowStrings.tr(en);

String trfNow(String en, Map<String, Object> args) {
  var out = trNow(en);
  args.forEach((k, v) => out = out.replaceAll('{$k}', '$v'));
  return out;
}

// 2024-01-01 is a Monday, so day N of that January is ISO weekday N.
List<String> _weekdays(String pattern) =>
    [for (var d = 1; d <= 7; d++) DateFormat(pattern).format(DateTime(2024, 1, d))];
List<String> _months(String pattern) =>
    [for (var m = 1; m <= 12; m++) DateFormat(pattern).format(DateTime(2024, m))];

List<String> get weekdaysLong => _weekdays('EEEE');
List<String> get weekdaysShort => _weekdays('E');
List<String> get weekdaysNarrow => _weekdays('EEEEE');
List<String> get monthsLong => _months('LLLL');
List<String> get monthsShort => _months('LLL');

/// Calendar grid header, Sunday first.
List<String> get calendarWeekdayHeader {
  if (nowStrings.langIdx == 0) return const ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'];
  final d = weekdaysNarrow;
  return [d[6], ...d.take(6)];
}

/// Plural pair: [one] when [n] is 1, else [other]. Both use `{n}`.
String trNowN(int n, String one, String other) => trfNow(n == 1 ? one : other, {'n': n});
