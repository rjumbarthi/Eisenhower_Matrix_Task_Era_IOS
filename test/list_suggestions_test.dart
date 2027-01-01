import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/screens/tasks/lists_screen.dart';

void main() {
  test('shopping suggestions carry no grocery items', () {
    final grocery = listSuggestions('Grocery Shopping');
    final shopping = listSuggestions('Shopping');
    expect(grocery, contains('Milk'));
    expect(shopping, isNotEmpty);
    expect(shopping.toSet().intersection(grocery.toSet()), isEmpty);
    expect(listSuggestions('Pay Bills'), isEmpty);
  });
}
