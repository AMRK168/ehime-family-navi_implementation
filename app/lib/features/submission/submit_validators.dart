// 掲載申請フォームの入力検証(画面から切り離した純粋関数)。

/// 必須の文字列。空白だけも不可。
String? validateRequired(String? value, String label) =>
    (value ?? '').trim().isEmpty ? '$labelを入力してください' : null;

final RegExp _phonePattern = RegExp(r'^\+?[0-9()\- ]{8,30}$');

/// 連絡先電話番号の簡易検証。サーバー(`submissions.ts`)と同じく、
/// 数字・`-`・`()`・空白(先頭の `+` のみ可)で、数字が10〜13桁であること。
String? validatePhone(String? value) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return '連絡先の電話番号を入力してください';
  final digits = text.replaceAll(RegExp(r'\D'), '').length;
  if (!_phonePattern.hasMatch(text) || digits < 10 || digits > 13) {
    return '電話番号の形式を確認してください(例: 089-123-4567)';
  }
  return null;
}
