import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences のラッパ。端末内だけに置く設定・キューを扱う。
///
/// 個人情報(氏名・メール・電話番号・住所)を保存するキーは作らない。
/// ニックネームはアプリ内表示用の任意文字列で、サーバーへ送らない。
class LocalPrefs {
  const LocalPrefs(this._prefs);

  final SharedPreferences _prefs;

  static const _listerCodeKey = 'lister_code';
  static const _themeModeKey = 'theme_mode';
  static const _nicknameKey = 'nickname';
  static const _logQueueKey = 'log_queue';
  static const _userAttributeKey = 'user_attribute';
  static const _crashLogKey = 'crash_log';

  /// 掲載者コード(`LISTER-XXXX-XXXX`)。未登録なら null。
  String? get listerCode => _prefs.getString(_listerCodeKey);
  Future<void> setListerCode(String code) =>
      _prefs.setString(_listerCodeKey, code);
  Future<void> removeListerCode() => _prefs.remove(_listerCodeKey);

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

  /// データリセット用。全キーを消す。
  Future<void> clearAll() => _prefs.clear();
}
