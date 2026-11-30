/// ページング付き一覧(api_contract 1.6)。`cursor` は不透明文字列としてそのまま次回に渡す。
class Paged<T> {
  const Paged({required this.items, this.nextCursor, this.hasMore = false});

  final List<T> items;
  final String? nextCursor;
  final bool hasMore;

  /// レスポンス全体(`{data:[...], pagination:{...}}`)から組み立てる。
  factory Paged.fromBody(
    Map<String, dynamic> body,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final data = body['data'] as List<dynamic>? ?? const [];
    final pagination = body['pagination'] as Map<String, dynamic>?;
    return Paged(
      items: [
        for (final e in data) fromJson(Map<String, dynamic>.from(e as Map)),
      ],
      nextCursor: pagination?['nextCursor'] as String?,
      hasMore: pagination?['hasMore'] as bool? ?? false,
    );
  }

  /// 次ページを連結した新しい [Paged] を返す(無限スクロール用)。
  Paged<T> append(Paged<T> next) => Paged(
    items: [...items, ...next.items],
    nextCursor: next.nextCursor,
    hasMore: next.hasMore,
  );
}
