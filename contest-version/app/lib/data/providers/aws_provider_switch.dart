/// AWS/Mock Provider切り替えインフラストラクチャ
///
/// FeatureFlagsに基づいてAWS実装とMock実装を切り替えるための
/// ユーティリティクラスとFallbackWrapperを提供する。
///
/// 【設計方針】
/// - フラグtrue → AWS実装を使用
/// - フラグfalse → Mock実装を使用
/// - APIタイムアウト（10秒）またはネットワークエラー → Mockにフォールバック
/// - フラグ切替時に進行中の操作を保護
///
/// Requirements: 10.2, 10.3, 10.4, 10.6
import 'dart:async';
import 'dart:developer' as developer;

import 'package:dio/dio.dart';

/// フォールバック時のタイムアウト閾値（10秒）
/// Requirements 10.4: API_Client実装が10秒以内にレスポンスを返さない場合にフォールバック
const Duration _fallbackTimeout = Duration(seconds: 10);

/// サービス操作のフォールバック結果を表す
class FallbackResult<T> {
  /// 操作の結果値
  final T value;

  /// フォールバックが発生したかどうか
  final bool didFallback;

  /// フォールバック理由（フォールバック発生時のみ）
  final String? fallbackReason;

  const FallbackResult({
    required this.value,
    this.didFallback = false,
    this.fallbackReason,
  });
}

/// AWS/Mock切り替えとフォールバックを管理するジェネリックラッパー。
///
/// [T] はサービスの抽象インターフェース型。
///
/// 機能:
/// - FeatureFlagに基づいてAWSまたはMock実装を選択
/// - AWS実装がタイムアウト（10秒）またはネットワークエラーの場合にMockにフォールバック
/// - 実行中オペレーションの安全性保証（フラグ切替時に進行中操作を保護）
///
/// Requirements: 10.2, 10.3, 10.4, 10.6
class FallbackWrapper<T> {
  /// AWS実装インスタンスを生成するファクトリ
  /// AWS実装クラスが存在しない段階ではnullを返してもよい
  final T? Function() _awsFactory;

  /// Mock実装インスタンス
  final T _mockInstance;

  /// 対応するFeatureFlagの値を返すゲッター
  final bool Function() _flagGetter;

  /// サービス名（ログ出力用）
  final String serviceName;

  /// 現在実行中のオペレーション数（進行中操作の保護用）
  int _activeOperations = 0;

  /// オペレーション開始時のフラグ状態を記録するスタック
  /// Requirements 10.6: 進行中操作は開始時の実装で完了させる
  final List<bool> _operationFlagStates = [];

  FallbackWrapper({
    required T? Function() awsFactory,
    required T mockInstance,
    required bool Function() flagGetter,
    required this.serviceName,
  })  : _awsFactory = awsFactory,
        _mockInstance = mockInstance,
        _flagGetter = flagGetter;

  /// 現在のフラグ状態に基づいて適切な実装を返す。
  /// 進行中オペレーションがない場合のみフラグを評価する。
  ///
  /// Requirements 10.2: フラグtrue → AWS実装
  /// Requirements 10.3: フラグfalse → Mock実装
  T get currentImplementation {
    if (_flagGetter()) {
      final aws = _awsFactory();
      if (aws != null) return aws;
      // AWS実装が未作成の場合はMockを返す
      _logWarning('AWS implementation not available, using mock');
      return _mockInstance;
    }
    return _mockInstance;
  }

  /// Mock実装を返す（フォールバック用）
  T get mockImplementation => _mockInstance;

  /// AWS実装が有効かどうか
  bool get isAwsEnabled => _flagGetter();

  /// 現在実行中のオペレーション数
  int get activeOperationCount => _activeOperations;

  /// サービスオペレーションをフォールバック付きで実行する。
  ///
  /// Requirements 10.4: タイムアウト（10秒）またはネットワークエラー時にMockフォールバック
  /// Requirements 10.6: 進行中操作は開始時の実装で完了させる
  ///
  /// [operation] AWS実装で実行する非同期操作
  /// [fallbackOperation] フォールバック時にMock実装で実行する非同期操作
  Future<FallbackResult<R>> executeWithFallback<R>({
    required Future<R> Function(T service) operation,
    required Future<R> Function(T service) fallbackOperation,
  }) async {
    // 操作開始時のフラグ状態を記録（Requirements 10.6）
    final flagAtStart = _flagGetter();
    _activeOperations++;
    _operationFlagStates.add(flagAtStart);

    try {
      if (!flagAtStart) {
        // フラグfalse → Mock実装を直接使用
        final result = await operation(_mockInstance);
        return FallbackResult(value: result);
      }

      // フラグtrue → AWS実装を試行
      final awsImpl = _awsFactory();
      if (awsImpl == null) {
        // AWS実装未作成 → Mockフォールバック
        _logWarning('AWS implementation not available');
        final result = await fallbackOperation(_mockInstance);
        return FallbackResult(
          value: result,
          didFallback: true,
          fallbackReason: 'AWS implementation not available for $serviceName',
        );
      }

      try {
        // タイムアウト付きでAWS実装を実行
        final result = await operation(awsImpl).timeout(_fallbackTimeout);
        return FallbackResult(value: result);
      } on TimeoutException {
        // Requirements 10.4: タイムアウト → Mockフォールバック
        _logWarning('API timeout (>${_fallbackTimeout.inSeconds}s)');
        final result = await fallbackOperation(_mockInstance);
        return FallbackResult(
          value: result,
          didFallback: true,
          fallbackReason:
              'Timeout: $serviceName did not respond within ${_fallbackTimeout.inSeconds}s',
        );
      } on DioException catch (e) {
        // Requirements 10.4: ネットワークエラー → Mockフォールバック
        if (_isNetworkError(e)) {
          _logWarning('Network error: ${e.type.name}');
          final result = await fallbackOperation(_mockInstance);
          return FallbackResult(
            value: result,
            didFallback: true,
            fallbackReason: 'Network error on $serviceName: ${e.type.name}',
          );
        }
        // ネットワークエラー以外のDioExceptionは再スロー
        rethrow;
      }
    } finally {
      _activeOperations--;
      _operationFlagStates.removeLast();
    }
  }

  /// 単純なサービス取得（フォールバックなしの直接取得）。
  /// Provider定義時に使用する。
  ///
  /// フラグ切替中に進行中のオペレーションがある場合は、
  /// 操作が完了するまで以前の実装を保持する。
  T resolve() {
    // 進行中のオペレーションがある場合は、最初の操作のフラグ状態を使用
    if (_activeOperations > 0 && _operationFlagStates.isNotEmpty) {
      final originalFlag = _operationFlagStates.first;
      if (originalFlag) {
        final aws = _awsFactory();
        return aws ?? _mockInstance;
      }
      return _mockInstance;
    }
    return currentImplementation;
  }

  /// DioExceptionがネットワーク関連のエラーかどうかを判定
  bool _isNetworkError(DioException e) {
    return e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError;
  }

  /// 警告ログを出力する
  void _logWarning(String reason) {
    developer.log(
      'FallbackWrapper[$serviceName]: $reason - falling back to mock',
      level: 900, // Warning level
      name: 'AwsProviderSwitch',
    );
  }
}

/// Provider切り替えユーティリティ関数群
///
/// 各サービスのRiverpod Providerで使用するヘルパー。
class AwsProviderSwitch {
  AwsProviderSwitch._();

  /// フラグに基づいてサービス実装を選択する。
  /// AWS実装がまだ存在しない場合はMock実装を返す。
  ///
  /// [flagEnabled] FeatureFlagsのフラグ値
  /// [awsFactory] AWS実装生成ファクトリ（nullを返すと未実装扱い）
  /// [mockInstance] Mock実装インスタンス
  /// [serviceName] サービス名（ログ用）
  ///
  /// Requirements 10.2, 10.3
  static T resolveService<T>({
    required bool flagEnabled,
    required T? Function() awsFactory,
    required T mockInstance,
    required String serviceName,
  }) {
    if (!flagEnabled) {
      return mockInstance;
    }

    final aws = awsFactory();
    if (aws != null) {
      return aws;
    }

    // AWS実装が未作成の場合はMockを返す（開発中の安全策）
    developer.log(
      'AwsProviderSwitch[$serviceName]: AWS implementation not available, using mock',
      level: 900,
      name: 'AwsProviderSwitch',
    );
    return mockInstance;
  }

  /// サービス操作を実行し、タイムアウトまたはネットワークエラー時にMockフォールバックする。
  ///
  /// [flagEnabled] FeatureFlagsのフラグ値
  /// [awsOperation] AWS実装で実行する操作
  /// [mockOperation] Mock実装で実行する操作（フォールバック用）
  /// [serviceName] サービス名（ログ用）
  ///
  /// Requirements 10.4
  static Future<T> executeWithFallback<T>({
    required bool flagEnabled,
    required Future<T> Function() awsOperation,
    required Future<T> Function() mockOperation,
    required String serviceName,
  }) async {
    if (!flagEnabled) {
      return mockOperation();
    }

    try {
      return await awsOperation().timeout(_fallbackTimeout);
    } on TimeoutException {
      developer.log(
        'AwsProviderSwitch[$serviceName]: Timeout (>${_fallbackTimeout.inSeconds}s) - falling back to mock',
        level: 900,
        name: 'AwsProviderSwitch',
      );
      return mockOperation();
    } on DioException catch (e) {
      if (_isNetworkDioError(e)) {
        developer.log(
          'AwsProviderSwitch[$serviceName]: Network error (${e.type.name}) - falling back to mock',
          level: 900,
          name: 'AwsProviderSwitch',
        );
        return mockOperation();
      }
      rethrow;
    }
  }

  /// DioExceptionがネットワーク関連のエラーかどうかを判定
  static bool _isNetworkDioError(DioException e) {
    return e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError;
  }
}

/// 進行中オペレーションを追跡するミックスイン。
///
/// サービス実装クラスに適用して、フラグ切替時の安全性を保証する。
///
/// Requirements 10.6: 進行中操作が完了するまで実装を切り替えない
mixin OperationGuard {
  int _pendingOperations = 0;

  /// 現在進行中のオペレーション数
  int get pendingOperations => _pendingOperations;

  /// オペレーションが進行中かどうか
  bool get hasActiveOperations => _pendingOperations > 0;

  /// 操作を保護付きで実行する。
  /// 実行中はフラグ切替の影響を受けない。
  Future<T> guardedOperation<T>(Future<T> Function() operation) async {
    _pendingOperations++;
    try {
      return await operation();
    } finally {
      _pendingOperations--;
    }
  }
}
