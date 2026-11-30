import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/log_entry.dart';
import '../../repositories/log_repository.dart';
import '../../repositories/repository_providers.dart';
import '../api/api_error.dart';
import '../session/session_providers.dart';
import '../storage/local_prefs.dart';
import '../storage/prefs_providers.dart';
import 'analytics_events.dart';

/// 行動ログの集約サービス(measurement_spec_v2 3章)。各画面は [log] を呼ぶだけ。
///
/// - メモリキュー + ローカル永続キュー(未送信分は再起動後も残る)。
/// - 10件たまるか30秒ごとに、最大50件ずつ `POST /logs`。
/// - 送信失敗は握りつぶしてキューに残し、次回再送する。ユーザー操作は止めない。
/// - アプリが非アクティブ/バックグラウンドになったら flush。
/// - ログイン前(userId なし)は送信せず溜める。
class AnalyticsService with WidgetsBindingObserver {
  AnalyticsService({
    required this._repository,
    required this._prefs,
    required this._canSend,
  });

  static const int batchThreshold = 10;
  static const int maxBatchSize = 50;
  static const int maxQueued = 500;
  static const Duration flushInterval = Duration(seconds: 30);

  final LogRepository _repository;
  final LocalPrefs _prefs;
  final bool Function() _canSend;

  final List<LogEntry> _queue = [];
  Timer? _timer;
  bool _flushing = false;
  bool _wasBackgrounded = false;

  /// 起動時に1回だけ呼ぶ。永続キューを復元し、`app_open`(コールドスタート)を記録する。
  void start() {
    for (final raw in _prefs.logQueue) {
      try {
        _queue.add(LogEntry.fromJson(jsonDecode(raw) as Map<String, dynamic>));
      } on Object {
        // 壊れた行は捨てる。
      }
    }
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(flushInterval, (_) => unawaited(flush()));
    log(AnalyticsEvents.appOpen, {AnalyticsKeys.isColdStart: true});
  }

  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }

  /// ログを1件記録する。許可リスト外の eventType / キー / 値型は落とす(debug では assert で検出)。
  void log(String eventType, [Map<String, Object?> payload = const {}]) {
    final typeOk = AnalyticsEvents.all.contains(eventType);
    assert(typeOk, 'analytics: 未定義の eventType: $eventType');
    if (!typeOk) return;

    final clean = <String, Object?>{};
    final rejected = <String>[];
    payload.forEach((key, value) {
      final valueOk =
          value == null || value is String || value is num || value is bool;
      if (AnalyticsKeys.allowed.contains(key) && valueOk) {
        clean[key] = value;
      } else {
        rejected.add(key);
      }
    });
    assert(rejected.isEmpty, 'analytics: 許可されていない payload: $rejected');

    _queue.add(
      LogEntry(
        eventType: eventType,
        payload: clean,
        clientTime: DateTime.now().toUtc(),
      ),
    );
    if (_queue.length > maxQueued) {
      _queue.removeRange(0, _queue.length - maxQueued);
    }
    _persist();
    if (_queue.length >= batchThreshold) unawaited(flush());
  }

  /// たまっているログを送る。失敗してもキューに残し、例外は投げない。
  Future<void> flush() async {
    if (_flushing || _queue.isEmpty || !_canSend()) return;
    _flushing = true;
    try {
      while (_queue.isNotEmpty) {
        final count = _queue.length < maxBatchSize
            ? _queue.length
            : maxBatchSize;
        final batch = _queue.sublist(0, count);
        try {
          await _repository.send(batch);
        } on ApiException catch (e) {
          // 400 は再送しても通らないので捨てる(詰まり防止)。それ以外は保持して次回再送。
          if (e.status != 400) break;
        }
        _queue.removeRange(0, count);
        _persist();
      }
    } finally {
      _flushing = false;
    }
  }

  /// データリセット時に未送信ログを破棄する。
  void clearQueue() {
    _queue.clear();
    _persist();
  }

  void _persist() {
    unawaited(
      _prefs.setLogQueue([for (final e in _queue) jsonEncode(e.toJson())]),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        if (_wasBackgrounded) {
          _wasBackgrounded = false;
          log(AnalyticsEvents.appOpen, {AnalyticsKeys.isColdStart: false});
        }
      case AppLifecycleState.inactive:
        unawaited(flush());
      case AppLifecycleState.paused ||
          AppLifecycleState.hidden ||
          AppLifecycleState.detached:
        _wasBackgrounded = true;
        unawaited(flush());
    }
  }
}

/// 行動ログサービス。`ref.read(analyticsProvider).log(eventType, payload)` で使う。
/// アプリ起動時(`EhimeNaviApp`)に watch されて開始する。
final analyticsProvider = Provider<AnalyticsService>((ref) {
  final service = AnalyticsService(
    repository: ref.watch(logRepositoryProvider),
    prefs: ref.watch(localPrefsProvider),
    canSend: () => ref.read(currentUserIdProvider) != null,
  )..start();
  ref.listen<String?>(currentUserIdProvider, (previous, next) {
    if (previous != null && next == null) service.clearQueue();
  });
  ref.onDispose(service.dispose);
  return service;
});
