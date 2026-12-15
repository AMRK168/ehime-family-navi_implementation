import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences のラッパ。端末内だけに置く設定・キューを扱う。
///
/// 個人情報(氏名・メール・電話番号・住所)を保存するキーは作らない。
/// ニックネームはアプリ内表示用の任意文字列で、サーバーへ送らない。
class LocalPrefs {
  const LocalPrefs(this._prefs);

  final SharedPreferences _prefs;

  static const _themeModeKey = 'theme_mode';
  static const _nicknameKey = 'nickname';
  static const _logQueueKey = 'log_queue';
  static const _userAttributeKey = 'user_attribute';
  static const _crashLogKey = 'crash_log';
  static const _threadLastSeenKey = 'thread_last_seen';

  /// `light` / `dark`。未設定なら null。
  String? get themeMode => _prefs.getString(_themeModeKey);
  Future<void> setThemeMode(String mode) =>
      _prefs.setString(_themeModeKey, mode);

  String get nickname => _prefs.getString(_nicknameKey) ?? '';
  Future<void> setNickname(String nickname) => nickname.isEmpty
      ? _prefs.remove(_nicknameKey)
      : _prefs.setString(_nicknameKey, nickname);

  /// 利用者属性(S-15)の入力値を再表示するための JSON 文字列。未保存なら null。
  /// 匿名の選択式データのみ。掲載申請の連絡先とは結びつけない。
  String? get userAttributeJson => _prefs.getString(_userAttributeKey);
  Future<void> setUserAttributeJson(String json) =>
      _prefs.setString(_userAttributeKey, json);

  /// 未送信ログ(JSON文字列のリスト)。
  List<String> get logQueue => _prefs.getStringList(_logQueueKey) ?? const [];
  Future<void> setLogQueue(List<String> queue) =>
      _prefs.setStringList(_logQueueKey, queue);

  /// 端末内クラッシュログ(JSON文字列のリスト、古い順)。サーバーへは送らない。
  List<String> get crashLog => _prefs.getStringList(_crashLogKey) ?? const [];
  Future<void> setCrashLog(List<String> entries) =>
      _prefs.setStringList(_crashLogKey, entries);

  /// 運営とのやりとりの、スレッドごとの「最後に見た日時」(threadId → ISO 8601)。
  /// 未読の判定だけに使う(サーバーは既読を持たない)。メッセージの本文は保存しない。
  Map<String, String> get threadLastSeen {
    final raw = _prefs.getString(_threadLastSeenKey);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      return {
        for (final e in decoded.entries)
          if (e.value is String) '${e.key}': e.value as String,
      };
    } on FormatException {
      return const {};
    }
  }

  Future<void> setThreadLastSeen(Map<String, String> lastSeen) =>
      _prefs.setString(_threadLastSeenKey, jsonEncode(lastSeen));

  /// データリセット用。全キーを消す(スレッドの「最後に見た日時」も含む)。
  Future<void> clearAll() => _prefs.clear();
}
