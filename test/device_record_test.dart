import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/services/device_record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _NoCloud implements SupabaseClient {
  @override
  dynamic noSuchMethod(Invocation i) => throw StateError('cloud used: ${i.memberName}');
}

void main() {
  test('nothing is recorded while usage analytics is off', () async {
    await recordDevice(_NoCloud(), enabled: false, appVersion: 'v1');
  });
}
