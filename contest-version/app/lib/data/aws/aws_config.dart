/// AWS API設定定数
///
/// バックエンドAPI接続に使用する共通設定値を定義する。
/// Requirements 14.4: Centralized HTTP configuration including base URL, timeout 30 seconds.
class AwsConfig {
  AwsConfig._();

  /// APIベースURL (API Gateway)
  static const String baseUrl =
      'https://gc0e1nkc35.execute-api.ap-northeast-1.amazonaws.com/dev';

  /// Cognito User Pool ID
  static const String userPoolId = 'ap-northeast-1_cHzQDTDCB';

  /// Cognito User Pool Client ID
  static const String userPoolClientId = '3c6es3qtkf2t0sgujebnrf78vs';

  /// CloudFront CDN ドメイン（画像配信用）
  static const String cdnDomain = 'd3oqzbllfv6d2y.cloudfront.net';

  /// S3 アセットバケット名
  static const String assetsBucket = 'ehime-navi-assets-dev';

  /// AWSリージョン
  static const String region = 'ap-northeast-1';

  /// 接続タイムアウト（10秒）
  static const Duration connectTimeout = Duration(seconds: 10);

  /// レスポンス受信タイムアウト（10秒）
  static const Duration receiveTimeout = Duration(seconds: 10);

  /// リトライ最大回数
  static const int maxRetries = 2;

  /// リトライ基本遅延（指数バックオフの起点）
  static const Duration retryBaseDelay = Duration(seconds: 1);
}
