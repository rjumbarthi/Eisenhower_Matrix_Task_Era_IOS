import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/services/login_log.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the install id is random hex and stays the same', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final first = await installId(prefs);
    expect(first, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(await installId(prefs), first);
  });
}
