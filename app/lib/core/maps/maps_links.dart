import '../../models/event.dart';

// 地図アプリでイベント会場までのルートを開くURL。Google マップの公式 URL(Maps URLs)を使う。
// https://developers.google.com/maps/documentation/urls/get-started
// 出発地を指定しないので、端末の現在地からのルートがすぐ表示される(スマホは Google マップのアプリ、PC はブラウザ)。
// API キーは不要で、料金もかからない。

/// [event] の会場までのルートを開く URL。場所の名前も座標も無ければ null(ボタンを出さない)。
///
/// 目的地の決め方(正確な順):
/// 1. Google の place_id と場所名がある → 場所名 + place_id(施設そのものを指す)
/// 2. 座標がある → 緯度,経度
/// 3. 場所名だけ → 「愛媛県 + 場所名」で検索(県外の同名の場所に飛ばないように)
Uri? directionsUri(Event event, {String? locationName}) {
  final name = locationName?.trim();
  final hasName = name != null && name.isNotEmpty;
  final placeId = event.placeId;
  final lat = event.latitude;
  final lng = event.longitude;
  String destination;
  String? destinationPlaceId;
  if (hasName && placeId != null && placeId.isNotEmpty) {
    destination = name;
    destinationPlaceId = placeId;
  } else if (lat != null && lng != null) {
    destination = '$lat,$lng';
  } else if (hasName) {
    destination = name.contains('愛媛') ? name : '愛媛県 $name';
  } else {
    return null;
  }
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': destination,
    'destination_place_id': ?destinationPlaceId,
  });
}
