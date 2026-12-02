// API の日時文字列と DateTime の相互変換(api_contract 1.4)。

/// ISO 8601 / `YYYY-MM-DD` の文字列を DateTime にする。不正・null は null。
DateTime? parseDateTime(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.tryParse(value);
}

/// 時刻を含む日時文字列か(`2026-11-03T09:00:00Z` は true、`2026-11-03` は false)。
/// AI収集のイベントは日付だけ(時刻不明)で届くため、表示で 0:00 と断言しないために使う。
bool hasTimePart(Object? value) => value is String && value.contains('T');

/// 日時を UTC の ISO 8601 文字列にする(例 `2026-11-03T09:00:00.000Z`)。
String? toApiDateTime(DateTime? value) => value?.toUtc().toIso8601String();

/// 日付のみ `YYYY-MM-DD`。渡された DateTime の年月日をそのまま使う(DatePicker の値向け)。
String formatYmd(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}
