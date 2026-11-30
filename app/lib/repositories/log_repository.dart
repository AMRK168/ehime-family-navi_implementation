import 'package:dio/dio.dart';

import '../core/api/api_error.dart';
import '../models/log_entry.dart';

/// 行動ログ送信API(api_contract 2.6)。通常は `AnalyticsService` だけが使う。
class LogRepository {
  const LogRepository(this._dio);

  final Dio _dio;

  /// `POST /logs`。1回最大50件。`202` で受理される。未知の eventType は `400 VALIDATION_ERROR`。
  Future<void> send(List<LogEntry> entries) => guardApi(() async {
    await _dio.post<dynamic>(
      '/logs',
      data: {'events': entries.map((e) => e.toJson()).toList()},
    );
  });
}
