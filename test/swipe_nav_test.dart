import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/widgets/swipe_nav.dart';

void main() {
  testWidgets('swipes report a direction; inner lists and small drags do not', (t) async {
    final got = <(int, bool)>[];
    await t.pumpWidget(MaterialApp(
      home: SwipeNav(
        onSwipe: (d, edge) => got.add((d, edge)),
        child: Column(children: [
          SizedBox(
            height: 100,
            child: ListView(
              key: const Key('row'),
              scrollDirection: Axis.horizontal,
              children: [for (var i = 0; i < 30; i++) SizedBox(width: 100, child: Text('$i'))],
            ),
          ),
          const Expanded(child: ColoredBox(color: Colors.black, child: SizedBox.expand())),
        ]),
      ),
    ));
    await t.flingFrom(const Offset(400, 400), const Offset(-200, 0), 1000);
    await t.flingFrom(const Offset(400, 400), const Offset(200, 0), 1000);
    await t.flingFrom(const Offset(5, 400), const Offset(200, 0), 1000);
    expect(got, [(1, false), (-1, false), (-1, true)]);

    await t.flingFrom(const Offset(400, 50), const Offset(-200, 0), 1000);
    await t.dragFrom(const Offset(400, 400), const Offset(-40, 0));
    await t.flingFrom(const Offset(400, 400), const Offset(0, -200), 1000);
    expect(got, hasLength(3));
  });
}
