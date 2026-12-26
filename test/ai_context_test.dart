import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/services/ai_context.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('published only after consent', () async {
    SharedPreferences.setMockInitialValues({
      'kaal.quadNames': ['Now', 'Plan', 'Pass', 'Drop'],
    });
    final prefs = await SharedPreferences.getInstance();
    expect(aiContextItem(prefs, 'u', 330, 5), isNull);
    await prefs.setBool('connect_ai_agreed', true);
    expect(aiContextItem(prefs, 'u', 330, 5)!['data'], {
      'quadrant_names': ['Now', 'Plan', 'Pass', 'Drop'],
      'utc_offset_minutes': 330,
    });
    // Pushing wakes realtime, which syncs again: unchanged context must not be re-sent.
    await markAiContextSent(prefs, 'u', aiContextItem(prefs, 'u', 330, 5)!);
    expect(aiContextItem(prefs, 'u', 330, 99), isNull);
    expect(aiContextItem(prefs, 'u', 60, 99), isNotNull);
    expect(aiContextItem(prefs, 'other', 330, 99), isNotNull);
  });
}
