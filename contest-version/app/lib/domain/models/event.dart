/// 位置情報
class GeoLocation {
  final double latitude;
  final double longitude;
  final String? address;

  const GeoLocation({
    required this.latitude,
    required this.longitude,
    this.address,
  });
}

/// イベント詳細（API取得用）
class EventDetail {
  final String id;
  final String title;
  final String description;
  final String category;
  final String? sponsorId;
  final bool requiresReservation;
  final DateTime dateTime;
  final GeoLocation location;
  final String? imageUrl;
  final String? reservationUrl;

  const EventDetail({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    this.sponsorId,
    required this.requiresReservation,
    required this.dateTime,
    required this.location,
    this.imageUrl,
    this.reservationUrl,
  });
}

/// イベントモデル
class Event {
  final String id;
  final String title;
  final String category;
  final String? sponsorId;
  final bool requiresReservation;
  final DateTime dateTime;
  final GeoLocation location;
  final DateTime? createdAt;

  const Event({
    required this.id,
    required this.title,
    required this.category,
    this.sponsorId,
    required this.requiresReservation,
    required this.dateTime,
    required this.location,
    this.createdAt,
  });

  /// 掲載期限を計算する
  ///
  /// - 開催日時指定あり → その日まで掲載
  /// - 開催日時指定なし → created_at + 30日
  /// - created_atもnull → 無期限（far future）
  DateTime get displayDeadline {
    // dateTimeがepoch（1970年）に近い場合は「指定なし」とみなす
    final hasEventDate = dateTime.year > 2000;
    if (hasEventDate) {
      return dateTime;
    }
    if (createdAt != null) {
      return createdAt!.add(const Duration(days: 30));
    }
    // フォールバック: 無期限
    return DateTime(2099, 12, 31);
  }

  /// 現在掲載中かどうか
  bool get isDisplayable {
    final now = DateTime.now();
    // 掲載期限の日の23:59:59まで表示
    final deadline = DateTime(
      displayDeadline.year,
      displayDeadline.month,
      displayDeadline.day,
      23, 59, 59,
    );
    return now.isBefore(deadline) || now.isAtSameMomentAs(deadline);
  }
}
