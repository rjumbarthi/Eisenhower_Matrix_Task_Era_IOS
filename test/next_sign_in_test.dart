import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/services/auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('nextSignIn skips replayed events and errors', () async {
    final old = AuthState(AuthChangeEvent.signedIn, null);
    final fresh = AuthState(AuthChangeEvent.signedIn, null);
    final live = StreamController<AuthState>.broadcast();
    // Like gotrue's ReplaySubject: a new listener first gets the backlog.
    final replaying = Stream<AuthState>.multi((c) {
      c.addError(const AuthException('old failure'));
      c.add(old);
      live.stream.listen(c.add, onError: c.addError);
    });
    var launched = false;
    final result = await nextSignIn(replaying, () async {
      launched = true;
      scheduleMicrotask(() => live.add(fresh));
    });
    expect(launched, isTrue);
    expect(identical(result, fresh), isTrue);
  });
}
