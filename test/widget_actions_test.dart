import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/services/dtn_widget_bridge.dart';

void main() {
  test('voice inbox keeps titles and drops junk', () {
    expect(parseVoiceInbox('[" Buy milk, eggs ","",3]'), ['Buy milk, eggs']);
    expect(parseVoiceInbox('not json'), isEmpty);
  });

  test('parses queued widget actions and drops malformed parts', () {
    expect(parseWidgetActions('done:12,start:3,add:0'),
        [('done', 12), ('start', 3), ('add', 0)]);
    expect(parseWidgetActions(',done:,x,done:1:2,done:7'), [('done', 7)]);
  });
}
