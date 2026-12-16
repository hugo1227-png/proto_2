/// Consistent bounded REST pagination; older servers without metadata stop at page 1.
class ApiPage<T> {
  const ApiPage(this.items, this.nextOffset);
  factory ApiPage.fromJson(Map data, T Function(Map) decode) => ApiPage<T>(
    (data['items'] as List).map((item) => decode(item as Map)).toList(),
    (data['nextOffset'] as num?)?.toInt(),
  );
  final List<T> items;
  final int? nextOffset;

  ApiPage<T> append(ApiPage<T> next, String Function(T) keyOf) {
    final byId = <String, T>{for (final item in items) keyOf(item): item};
    for (final item in next.items) {
      byId[keyOf(item)] = item;
    }
    return ApiPage<T>(byId.values.toList(), next.nextOffset);
  }
}

String pagePath(String path, int offset, {int limit = 20}) =>
    '$path${path.contains('?') ? '&' : '?'}limit=$limit&offset=$offset';
