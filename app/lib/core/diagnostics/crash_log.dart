import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../storage/local_prefs.dart';

/// 端末内だけに残すクラッシュログ(S-14「クラッシュログ」)。サーバーへは送らない。
///
/// 個人情報を含みうる値を保存しないよう、例外の型名・先頭の短いメッセージ・
/// スタックの先頭数行だけを切り詰めて残す。最大 [maxEntries] 件で古いものから捨てる。
class CrashLog {
  const CrashLog(this._prefs);

  final LocalPrefs _prefs;

  static const int maxEntries = 20;
  static const int _maxMessageLength = 200;
  static const int _maxStackLines = 6;

  /// 新しい順。壊れた記録は読み飛ばす。
  List<CrashEntry> read() {
    final entries = <CrashEntry>[];
    for (final raw in _prefs.crashLog) {
      try {
        entries.add(CrashEntry.fromJson(jsonDecode(raw) as Map<String, dynamic>));
      } catch (_) {
        continue;
      }
    }
    return entries.reversed.toList();
  }

  Future<void> record(Object error, StackTrace? stack) async {
    final entry = CrashEntry(
      time: DateTime.now(),
      type: error.runtimeType.toString(),
      message: _trim(error.toString(), _maxMessageLength),
      stack: (stack?.toString() ?? '')
          .split('\n')
          .take(_maxStackLines)
          .join('\n'),
    );
    final queue = [..._prefs.crashLog, jsonEncode(entry.toJson())];
    final start = queue.length > maxEntries ? queue.length - maxEntries : 0;
    await _prefs.setCrashLog(queue.sublist(start));
  }

  Future<void> clear() => _prefs.setCrashLog(const []);

  static String _trim(String text, int max) =>
      text.length <= max ? text : '${text.substring(0, max)}…';
}

@immutable
class CrashEntry {
  const CrashEntry({
    required this.time,
    required this.type,
    required this.message,
    required this.stack,
  });

  final DateTime time;
  final String type;
  final String message;
  final String stack;

  factory CrashEntry.fromJson(Map<String, dynamic> json) => CrashEntry(
        time: DateTime.parse(json['time'] as String),
        type: json['type'] as String,
        message: json['message'] as String,
        stack: json['stack'] as String,
      );

  Map<String, dynamic> toJson() => {
        'time': time.toIso8601String(),
        'type': type,
        'message': message,
        'stack': stack,
      };
}

/// Flutter / Platform の未処理エラーを [CrashLog] に記録するフックを入れる。
/// 既存のハンドラ(コンソール出力など)は維持する。
void installCrashLogHooks(CrashLog log) {
  final previousFlutterHandler = FlutterError.onError;
  FlutterError.onError = (details) {
    log.record(details.exception, details.stack);
    previousFlutterHandler?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    log.record(error, stack);
    return false;
  };
}
