import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../domain/models/notification_settings.dart';
import '../../domain/models/user_settings.dart';
import 'database_helper.dart';

/// SQLite版永続化サービス
/// 設定と予約済みイベントIDをSQLiteのsettingsテーブルとreservationsテーブルで管理する。
/// 既存のPersistenceService（SharedPreferences版）と同等の機能を提供する。
class SqlitePersistenceService {
  late final Database _db;
  bool _initialized = false;

  /// 初期化（DBインスタンスを取得）
  Future<void> initialize() async {
    _db = await DatabaseHelper.database;
    _initialized = true;
  }

  // ═══════════════════════════════════════════════════════════════
  // 汎用設定保存/取得
  // ═══════════════════════════════════════════════════════════════

  /// キーバリュー形式で設定を保存する
  Future<void> saveSetting(String key, String value) async {
    if (!_initialized) await initialize();
    await _db.insert(
      'settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// キーに対応する設定値を取得する（存在しなければnull）
  Future<String?> getSetting(String key) async {
    if (!_initialized) await initialize();
    final maps = await _db.query(
      'settings',
      where: 'key = ?',
      whereArgs: [key],
    );
    if (maps.isEmpty) return null;
    return maps.first['value'] as String?;
  }

  // ═══════════════════════════════════════════════════════════════
  // 設定保存メソッド群（PersistenceServiceと同じAPI）
  // ═══════════════════════════════════════════════════════════════

  /// カラーテーマを保存する
  Future<void> saveColorTheme(AppColorTheme theme) =>
      saveSetting('colorTheme', theme.name);

  /// 表示モード（明/暗）を保存する
  Future<void> saveBrightness(AppBrightness b) =>
      saveSetting('brightness', b.name);

  /// チェックイン方式を保存する
  Future<void> saveCheckinMethod(CheckinMethod m) =>
      saveSetting('checkinMethod', m.name);

  /// ニックネームを保存する
  Future<void> saveNickname(String n) => saveSetting('nickname', n);

  /// 地域を保存する
  Future<void> saveRegion(String r) => saveSetting('region', r);

  /// 通知設定をJSON形式で保存する
  Future<void> saveNotificationSettings(NotificationSettings s) =>
      saveSetting('notification', jsonEncode(s.toJson()));

  // ═══════════════════════════════════════════════════════════════
  // 設定復元メソッド群
  // ═══════════════════════════════════════════════════════════════

  /// 保存済みの設定を復元してUserSettingsオブジェクトを返す
  /// 値が存在しない場合はデフォルト値にフォールバックする
  Future<UserSettings> restoreSettings() async {
    final colorName = await getSetting('colorTheme');
    final brightnessName = await getSetting('brightness');
    final checkinName = await getSetting('checkinMethod');
    final nickname = await getSetting('nickname');
    final region = await getSetting('region');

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
  Future<NotificationSettings> restoreNotificationSettings() async {
    final json = await getSetting('notification');
    if (json == null) return const NotificationSettings();
    return NotificationSettings.fromJson(
      jsonDecode(json) as Map<String, dynamic>,
    );
  }

  // ═══════════════════════════════════════════════════════════════
  // 予約済みイベントID管理
  // ═══════════════════════════════════════════════════════════════

  /// イベントIDを予約済みとして保存する
  Future<void> addReservation(String eventId) async {
    if (!_initialized) await initialize();
    await _db.insert(
      'reservations',
      {
        'event_id': eventId,
        'reserved_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// 予約済みイベントIDを削除する
  Future<void> removeReservation(String eventId) async {
    if (!_initialized) await initialize();
    await _db.delete(
      'reservations',
      where: 'event_id = ?',
      whereArgs: [eventId],
    );
  }

  /// 全予約済みイベントIDセットを取得する
  Future<Set<String>> getReservedEventIds() async {
    if (!_initialized) await initialize();
    final maps = await _db.query('reservations');
    return maps.map((m) => m['event_id'] as String).toSet();
  }

  // ═══════════════════════════════════════════════════════════════
  // データリセット
  // ═══════════════════════════════════════════════════════════════

  /// すべてのデータを削除し、初期状態に戻す
  Future<void> resetAll() async {
    await DatabaseHelper.resetDatabase();
    _initialized = false;
  }
}
