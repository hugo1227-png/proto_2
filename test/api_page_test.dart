import 'package:flutter_test/flutter_test.dart';
import 'package:proto_2/services/api_page.dart';

void main() {
  test('page parsing, append, de-duplication, next offset', () {
    final first = ApiPage<String>.fromJson({
      'items': [
        {'id': 'a'},
        {'id': 'b'},
      ],
      'nextOffset': 2,
    }, (m) => m['id'] as String);
    final next = ApiPage<String>.fromJson({
      'items': [
        {'id': 'b'},
        {'id': 'c'},
      ],
      'nextOffset': null,
    }, (m) => m['id'] as String);
    final merged = first.append(next, (id) => id);
    expect(first.nextOffset, 2);
    expect(merged.items, ['a', 'b', 'c']);
    expect(merged.nextOffset, isNull);
    expect(
      pagePath('/social/feed?scope=friends', 20),
      '/social/feed?scope=friends&limit=20&offset=20',
    );
  });
}
