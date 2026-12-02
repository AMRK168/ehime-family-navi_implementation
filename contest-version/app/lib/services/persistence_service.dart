import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/user_settings.dart';
import '../domain/models/notification_settings.dart';
import '../domain/models/group.dart';

/// 永続化サービス
/// shared_preferences上にJSON文字列で設定・グループ・関係者コードを保存する。
/// 各メソッドは即時保存/復元を行い、アプリ再起動後もデータを維持する。
class PersistenceService {
  // ─── 保存キー定数 ───
  static const _keyColorTheme = 'settings_colorTheme';
  static const _keyBrightness = 'settings_brightness';
  static const _keyCheckinMethod = 'settings_checkinMethod';
  static const _keyNickname = 'settings_nickname';
  static const _keyRegion = 'settings_region';
  static const _keyNotification = 'settings_notification';
  static const _keyGroups = 'data_groups';
  static const _keyStaffCodes = 'data_staffCodes';
  static const _keyReservedEventIds = 'data_reservedEventIds';

  /// 外部から SharedPreferences インスタンスを受け取る
  final SharedPreferences _prefs;

  /// コンストラクタ
  /// [prefs] SharedPreferencesインスタンスを外部から注入する
  PersistenceService(SharedPreferences prefs) : _prefs = prefs;

  // ═══════════════════════════════════════════════════════════════
  // 設定保存メソッド群
  // ═══════════════════════════════════════════════════════════════

  /// カラーテーマを保存する
  Future<void> saveColorTheme(AppColorTheme theme) async {
    await _prefs.setString(_keyColorTheme, theme.name);
  }

  /// 表示モード（明/暗）を保存する
  Future<void> saveBrightness(AppBrightness brightness) async {
    await _prefs.setString(_keyBrightness, brightness.name);
  }

  /// チェックイン方式を保存する
  Future<void> saveCheckinMethod(CheckinMethod method) async {
    await _prefs.setString(_keyCheckinMethod, method.name);
  }

  /// ニックネームを保存する
  Future<void> saveNickname(String nickname) async {
    await _prefs.setString(_keyNickname, nickname);
  }

  /// 地域を保存する
  Future<void> saveRegion(String region) async {
    await _prefs.setString(_keyRegion, region);
  }

  /// 通知設定をJSON形式で保存する
  Future<void> saveNotificationSettings(NotificationSettings settings) async {
    await _prefs.setString(_keyNotification, jsonEncode(settings.toJson()));
  }

  // ═══════════════════════════════════════════════════════════════
  // 設定復元メソッド群
  // ═══════════════════════════════════════════════════════════════

  /// 保存済みの設定を復元してUserSettingsオブジェクトを返す
  /// 値が存在しない場合はデフォルト値にフォールバックする
  UserSettings restoreSettings() {
    final colorName = _prefs.getString(_keyColorTheme);
    final brightnessName = _prefs.getString(_keyBrightness);
    final checkinName = _prefs.getString(_keyCheckinMethod);
    final nickname = _prefs.getString(_keyNickname);
    final region = _prefs.getString(_keyRegion);

    return UserSettings(
      colorTheme: colorName != null
          ? AppColorTheme.values.byName(colorName)
          : AppColorTheme.purple,
      brightness: brightnessName != null
          ? AppBrightness.values.byName(brightnessName)
          : AppBrightness.light,
      defaultCheckinMethod: checkinName != null
          ? CheckinMethod.values.byName(checkinName)
          : CheckinMethod.nfcTouch,
      nickname: nickname ?? '',
      region: region ?? '',
    );
  }

  /// 保存済みの通知設定を復元して返す
  /// 値が存在しない場合はデフォルトのNotificationSettingsを返す
  NotificationSettings restoreNotificationSettings() {
    final json = _prefs.getString(_keyNotification);
    if (json == null) return const NotificationSettings();
    return NotificationSettings.fromJson(
      jsonDecode(json) as Map<String, dynamic>,
    );
  }

  // ═══════════════════════════════════════════════════════════════
  // グループ保存/復元
  // ═══════════════════════════════════════════════════════════════

  /// グループリストをJSON化して保存する
  Future<void> saveGroups(List<AppGroup> groups) async {
    final jsonList = groups.map((g) => _groupToJson(g)).toList();
    await _prefs.setString(_keyGroups, jsonEncode(jsonList));
  }

  /// 保存済みグループリストを復元して返す
  /// 値が存在しない場合は空リストを返す
  List<AppGroup> restoreGroups() {
    final json = _prefs.getString(_keyGroups);
    if (json == null) return [];
    final list = jsonDecode(json) as List<dynamic>;
    return list
        .map((e) => _groupFromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ═══════════════════════════════════════════════════════════════
  // 関係者コード保存/復元
  // ═══════════════════════════════════════════════════════════════

  /// 関係者コード文字列リストを保存する
  Future<void> saveStaffCodes(List<String> codes) async {
    await _prefs.setStringList(_keyStaffCodes, codes);
  }

  /// 保存済み関係者コードリストを復元して返す
  /// 値が存在しない場合は空リストを返す
  List<String> restoreStaffCodes() {
    return _prefs.getStringList(_keyStaffCodes) ?? [];
  }

  // ═══════════════════════════════════════════════════════════════
  // 予約済みイベントID保存/復元
  // ═══════════════════════════════════════════════════════════════

  /// 予約済みイベントIDセットを保存する
  Future<void> saveReservedEventIds(Set<String> ids) async {
    await _prefs.setStringList(_keyReservedEventIds, ids.toList());
  }

  /// 保存済み予約済みイベントIDセットを復元して返す
  /// 値が存在しない場合は空Setを返す
  Set<String> restoreReservedEventIds() {
    return (_prefs.getStringList(_keyReservedEventIds) ?? []).toSet();
  }

  // ═══════════════════════════════════════════════════════════════
  // データリセット
  // ═══════════════════════════════════════════════════════════════

  /// すべての保存データを削除し、初期状態に戻す
  Future<void> resetAll() async {
    await _prefs.clear();
  }

  // ═══════════════════════════════════════════════════════════════
  // 内部ヘルパー（グループJSON変換）
  // ═══════════════════════════════════════════════════════════════

  /// AppGroupオブジェクトをJSON Map に変換する
  Map<String, dynamic> _groupToJson(AppGroup g) => {
        'groupId': g.groupId,
        'type': g.type.name,
        'name': g.name,
        'memberIds': g.memberIds,
        'adminId': g.adminId,
        'inviteCode': g.inviteCode,
        'status': g.status.name,
        'createdAt': g.createdAt.toIso8601String(),
      };

  /// JSON MapからAppGroupオブジェクトを復元する
  AppGroup _groupFromJson(Map<String, dynamic> json) => AppGroup(
        groupId: json['groupId'] as String,
        type: GroupType.values.byName(json['type'] as String),
        name: json['name'] as String,
        memberIds: List<String>.from(json['memberIds'] as List<dynamic>),
        adminId: json['adminId'] as String?,
        inviteCode: json['inviteCode'] as String,
        status: GroupStatus.values.byName(json['status'] as String),
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}
