import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/event.dart';
import '../../domain/models/weather_hint.dart';
import '../../services/weather_service.dart';

/// WeatherServiceのシングルトンプロバイダー
final weatherServiceProvider = Provider<WeatherService>((ref) {
  return WeatherService();
});

/// イベントごとの天気予報プロバイダー
///
/// Event を引数に取り、そのイベントの日時・場所に基づいた
/// WeatherHint を非同期で返す。取得失敗時はnull。
/// UI側ではこのプロバイダーを参照して、カード左端の色と
/// 右上の降水確率テキストを表示する。
final eventWeatherProvider =
    FutureProvider.family<WeatherHint?, Event>((ref, event) async {
  final service = ref.read(weatherServiceProvider);
  return service.getWeatherForEvent(
    latitude: event.location.latitude,
    longitude: event.location.longitude,
    date: event.dateTime,
  );
});
