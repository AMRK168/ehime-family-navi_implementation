/// 環境値。接続先はここだけから読む(直書き禁止)。
/// 指定方法: `flutter run -d chrome --dart-define=API_BASE_URL=https://example.com`
abstract final class Env {
  /// APIのベースURL。既定は同じPCで起動したローカルAPI(`backend` の `npm run dev`)。
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:3000',
  );
}
