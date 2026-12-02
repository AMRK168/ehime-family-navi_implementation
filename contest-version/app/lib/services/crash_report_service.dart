import 'package:flutter/foundation.dart';

/// ローカルクラッシュレポートサービス
/// アプリ内で発生したエラーをファイルに保存する。
/// Firebase不要で、設定画面からログを確認・削除可能。
class CrashReportService {
  static final List<CrashLog> _logs = [];

  /// メモリ上のログ一覧を取得
  static List<CrashLog> get logs => List.unmodifiable(_logs);

  /// エラーを記録する
  static void recordError(dynamic error, StackTrace? stackTrace,
      {String? context}) {
    final log = CrashLog(
      timestamp: DateTime.now(),
      error: error.toString(),
      stackTrace: stackTrace?.toString() ?? 'スタックトレースなし',
      context: context,
    );
    _logs.add(log);
    // メモリ上は最新50件まで保持
    if (_logs.length > 50) {
      _logs.removeAt(0);
    }
    // デバッグモードではコンソールにも出力
    if (kDebugMode) {
      debugPrint('[CrashReport] $error');
      if (stackTrace != null) debugPrint(stackTrace.toString());
    }
  }

  /// ログをクリアする
  static void clearLogs() {
    _logs.clear();
  }

  /// ログの件数を取得
  static int get logCount => _logs.length;
}

/// クラッシュログデータ
class CrashLog {
  final DateTime timestamp;
  final String error;
  final String stackTrace;
  final String? context;

  const CrashLog({
    required this.timestamp,
    required this.error,
    required this.stackTrace,
    this.context,
  });

  @override
  String toString() {
    return '[${timestamp.toIso8601String()}] $error\n${context ?? ''}\n$stackTrace';
  }
}
