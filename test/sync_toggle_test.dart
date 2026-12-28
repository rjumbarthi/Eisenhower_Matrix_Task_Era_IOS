import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:kaal_app/data/database.dart';
import 'package:kaal_app/services/sync_service.dart';

/// Fails the test on any use of the cloud.
class _NoCloud implements SupabaseClient {
  @override
  dynamic noSuchMethod(Invocation i) => throw StateError('cloud used: ${i.memberName}');
}

void main() {
  test('Cloud sync switched off never touches the cloud', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    var on = false;
    final sync = SyncService(db, _NoCloud(), enabled: () => on);

    await sync.syncAll();
    sync.startRealtime();

    on = true; // proves the guard above is what kept it quiet
    expect(sync.startRealtime, throwsStateError);
  });
}
