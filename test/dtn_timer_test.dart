import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/services/dtn_timer.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final t0 = DateTime(2026, 10, 1, 9);
  DateTime at(int s) => t0.add(Duration(seconds: s));

  test('start → pause → resume keeps elapsed time across the gap', () {
    var t = DtnTimer.start(7, 1500, t0);
    expect(t.running, isTrue);
    expect(t.endsAt, at(1500));

    t = t.pausedAt(at(600));            // 10 min focused
    expect(t.running, isFalse);
    expect(t.remainingAt(at(5000)), 900); // paused: clock doesn't move

    t = t.resumedAt(at(5000));
    expect(t.elapsedAt(at(5300)), 900);
    expect(t.endsAt, at(5900));
    expect(t.remainingAt(at(99999)), 0); // clamps at zero
  });

  test('round-trips through SharedPreferences', () async {
    SharedPreferences.setMockInitialValues({});
    final p = await SharedPreferences.getInstance();
    await DtnTimer.write(p, DtnTimer.start(3, 900, t0).pausedAt(at(60)));
    final back = DtnTimer.read(p)!;
    expect((back.taskId, back.totalSec, back.bankedSec, back.running), (3, 900, 60, false));
    await DtnTimer.write(p, null);
    expect(DtnTimer.read(p), isNull);
  });

  test('default session length by quadrant', () {
    expect([dtnSessionMins(null, 1), dtnSessionMins(null, 2), dtnSessionMins(null, 3)],
        [25, 50, 15]);
    expect(dtnSessionMins(40, 1), 40);
  });
}
