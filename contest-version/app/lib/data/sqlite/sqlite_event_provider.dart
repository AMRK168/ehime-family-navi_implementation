import 'package:sqflite/sqflite.dart';

import '../../domain/models/event.dart';
import '../../domain/models/family_profile.dart';
import '../../domain/repositories/event_provider.dart';
import 'database_helper.dart';

/// SQLite版イベントプロバイダー
/// EventProvider抽象IFを実装し、SQLiteからイベントデータを取得する。
/// 初回起動時にテーブルが空であればモックデータを挿入する。
class SqliteEventProvider implements EventProvider {
  late final Database _db;
  bool _initialized = false;

  /// 初期化（DBインスタンス取得 + 初期データ投入）
  Future<void> initialize() async {
    _db = await DatabaseHelper.database;
    // テーブルが空ならモックデータを挿入
    final count = Sqflite.firstIntValue(
      await _db.rawQuery('SELECT COUNT(*) FROM events'),
    );
    if (count == 0) {
      await _insertInitialData();
    }
    _initialized = true;
  }

  @override
  Future<List<Event>> fetchEvents({required FamilyProfile profile}) async {
    if (!_initialized) await initialize();

    // カテゴリフィルタなし → 全件取得
    if (profile.preferredCategories.isEmpty) {
      final maps = await _db.query('events');
      return maps.map((m) => _eventFromMap(m)).toList();
    }

    // カテゴリでフィルタ
    final placeholders =
        profile.preferredCategories.map((_) => '?').join(',');
    final maps = await _db.query(
      'events',
      where: 'category IN ($placeholders)',
      whereArgs: profile.preferredCategories,
    );
    return maps.map((m) => _eventFromMap(m)).toList();
  }

  @override
  Future<EventDetail> getEventDetail(String eventId) async {
    if (!_initialized) await initialize();

    final maps = await _db.query(
      'events',
      where: 'id = ?',
      whereArgs: [eventId],
    );
    final event = _eventFromMap(maps.first);
    // DBに保存された説明文を取得（なければデフォルト）
    final description = maps.first['description'] as String? ??
        '${event.title}の詳細情報です。家族で楽しめるイベントです。';

    return EventDetail(
      id: event.id,
      title: event.title,
      description: description,
      category: event.category,
      sponsorId: event.sponsorId,
      requiresReservation: event.requiresReservation,
      dateTime: event.dateTime,
      location: event.location,
    );
  }

  /// イベント更新（関係者画面用）
  @override
  Future<void> updateEvent(Event updated) async {
    if (!_initialized) await initialize();
    await _db.update(
      'events',
      _eventToMap(updated),
      where: 'id = ?',
      whereArgs: [updated.id],
    );
  }

  /// イベント更新（説明文付き）
  Future<void> updateEventWithDescription(Event updated, String description) async {
    if (!_initialized) await initialize();
    await _db.update(
      'events',
      _eventToMapWithDesc(updated, description),
      where: 'id = ?',
      whereArgs: [updated.id],
    );
  }

  /// 全イベントを初期データにリセットする（データリセット用）
  @override
  Future<void> resetEvents() async {
    if (!_initialized) await initialize();
    await _db.delete('events');
    await _insertInitialData();
  }

  /// DBマップからEventオブジェクトに変換する
  Event _eventFromMap(Map<String, dynamic> map) {
    return Event(
      id: map['id'] as String,
      title: map['title'] as String,
      category: map['category'] as String,
      sponsorId: map['sponsor_id'] as String?,
      requiresReservation: (map['requires_reservation'] as int) == 1,
      dateTime: DateTime.parse(map['date_time'] as String),
      location: GeoLocation(
        latitude: map['latitude'] as double,
        longitude: map['longitude'] as double,
        address: map['address'] as String?,
      ),
    );
  }

  /// EventオブジェクトからDBマップに変換する
  Map<String, dynamic> _eventToMap(Event event) {
    return {
      'id': event.id,
      'title': event.title,
      'category': event.category,
      'sponsor_id': event.sponsorId,
      'requires_reservation': event.requiresReservation ? 1 : 0,
      'date_time': event.dateTime.toIso8601String(),
      'latitude': event.location.latitude,
      'longitude': event.location.longitude,
      'address': event.location.address,
      'description': null, // 初期データはdescriptionなし
    };
  }

  /// EventオブジェクトとdescriptionをDBに保存するためのマップ
  Map<String, dynamic> _eventToMapWithDesc(Event event, String? description) {
    return {
      'id': event.id,
      'title': event.title,
      'category': event.category,
      'sponsor_id': event.sponsorId,
      'requires_reservation': event.requiresReservation ? 1 : 0,
      'date_time': event.dateTime.toIso8601String(),
      'latitude': event.location.latitude,
      'longitude': event.location.longitude,
      'address': event.location.address,
      'description': description,
    };
  }

  /// 初期データをDBに挿入する（いよ観ネットイベントデータ）
  Future<void> _insertInitialData() async {
    final initialEvents = [
      Event(
        id: 'evt_001',
        title: '新宮あじさい祭り',
        category: 'アウトドア',
        dateTime: DateTime(2026, 6, 13),
        requiresReservation: false,
        location: GeoLocation(
          latitude: 33.9667,
          longitude: 133.4833,
          address: '愛媛県四国中央市新宮町上山',
        ),
      ),
      Event(
        id: 'evt_002',
        title: '平家谷そうめん流し',
        category: '体験イベント',
        dateTime: DateTime(2026, 7, 1),
        requiresReservation: false,
        location: GeoLocation(
          latitude: 34.0500,
          longitude: 133.2000,
          address: '愛媛県今治市朝倉',
        ),
      ),
      Event(
        id: 'evt_003',
        title: 'とべ動物園「夜の動物園」',
        category: 'アトラクション',
        dateTime: DateTime(2026, 8, 8),
        requiresReservation: false,
        location: GeoLocation(
          latitude: 33.7889,
          longitude: 132.7239,
          address: '愛媛県伊予郡砥部町上原町240',
        ),
      ),
      Event(
        id: 'evt_004',
        title: '松山港まつり三津浜花火大会',
        category: 'アトラクション',
        dateTime: DateTime(2026, 8, 1),
        requiresReservation: false,
        location: GeoLocation(
          latitude: 33.8600,
          longitude: 132.7000,
          address: '愛媛県松山市三津ふ頭',
        ),
      ),
      Event(
        id: 'evt_005',
        title: '金曜ロードショーとジブリ展',
        category: '芸術',
        dateTime: DateTime(2026, 6, 20),
        requiresReservation: true,
        location: GeoLocation(
          latitude: 33.8389,
          longitude: 132.7617,
          address: '愛媛県松山市堀之内',
        ),
      ),
      Event(
        id: 'evt_006',
        title: 'みなと祭（おどり大会・花火大会）',
        category: '体験イベント',
        dateTime: DateTime(2026, 7, 24),
        requiresReservation: false,
        location: GeoLocation(
          latitude: 34.0660,
          longitude: 132.9978,
          address: '愛媛県今治市',
        ),
      ),
      Event(
        id: 'evt_007',
        title: '大洲のうかい',
        category: '体験イベント',
        dateTime: DateTime(2026, 7, 15),
        requiresReservation: true,
        location: GeoLocation(
          latitude: 33.5000,
          longitude: 132.5500,
          address: '愛媛県大洲市大洲',
        ),
      ),
      Event(
        id: 'evt_008',
        title: '第61回松山野球拳おどり',
        category: '体験イベント',
        sponsorId: 'sponsor_001',
        dateTime: DateTime(2026, 8, 7),
        requiresReservation: false,
        location: GeoLocation(
          latitude: 33.8390,
          longitude: 132.7660,
          address: '愛媛県松山市大街道・千舟町・堀之内',
        ),
      ),
      Event(
        id: 'evt_009',
        title: '第69回にいはま納涼花火大会',
        category: 'アトラクション',
        dateTime: DateTime(2026, 7, 31),
        requiresReservation: false,
        location: GeoLocation(
          latitude: 33.9600,
          longitude: 133.2800,
          address: '愛媛県新居浜市',
        ),
      ),
      Event(
        id: 'evt_010',
        title: '第19回書道パフォーマンス甲子園',
        category: '芸術',
        dateTime: DateTime(2026, 8, 2),
        requiresReservation: true,
        location: GeoLocation(
          latitude: 33.9800,
          longitude: 133.5500,
          address: '愛媛県四国中央市',
        ),
      ),
      Event(
        id: 'evt_011',
        title: '風早海まつり（納涼花火大会）',
        category: 'アトラクション',
        dateTime: DateTime(2026, 7, 25),
        requiresReservation: false,
        location: GeoLocation(
          latitude: 33.9100,
          longitude: 132.7500,
          address: '愛媛県松山市北条地区 鹿島海上',
        ),
      ),
      Event(
        id: 'evt_012',
        title: 'はたらく乗り物ワンダーランド',
        category: 'インドア',
        dateTime: DateTime(2026, 7, 11),
        requiresReservation: false,
        location: GeoLocation(
          latitude: 33.9500,
          longitude: 133.3000,
          address: '愛媛県新居浜市大生院2133-2',
        ),
      ),
      Event(
        id: 'evt_013',
        title: '和霊大祭うわじま牛鬼まつり',
        category: '体験イベント',
        dateTime: DateTime(2026, 7, 22),
        requiresReservation: false,
        location: GeoLocation(
          latitude: 33.2214,
          longitude: 132.5600,
          address: '愛媛県宇和島市',
        ),
      ),
      Event(
        id: 'evt_014',
        title: 'せとうちみなとマルシェ',
        category: 'アウトドア',
        dateTime: DateTime(2026, 7, 12),
        requiresReservation: false,
        location: GeoLocation(
          latitude: 34.0660,
          longitude: 132.9978,
          address: '愛媛県今治市片原町1丁目 今治港',
        ),
      ),
      Event(
        id: 'evt_015',
        title: '南楽園全国風りんまつりと夏のおもてなし',
        category: 'アウトドア',
        dateTime: DateTime(2026, 6, 27),
        requiresReservation: false,
        location: GeoLocation(
          latitude: 33.1300,
          longitude: 132.5800,
          address: '愛媛県宇和島市津島町近家甲1813',
        ),
      ),
      Event(
        id: 'evt_016',
        title: 'ガチャガチャ展',
        category: 'インドア',
        dateTime: DateTime(2026, 7, 18),
        requiresReservation: false,
        location: GeoLocation(
          latitude: 33.3800,
          longitude: 132.5000,
          address: '愛媛県西予市宇和町卯之町4-11-2',
        ),
      ),
    ];

    // バッチ挿入で高速化
    final batch = _db.batch();
    for (final event in initialEvents) {
      batch.insert('events', _eventToMap(event));
    }
    await batch.commit(noResult: true);
  }
}
