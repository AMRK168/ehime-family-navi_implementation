import 'package:dio/dio.dart';
import 'package:intl/intl.dart';

import '../domain/models/weather_hint.dart';

/// 天気予報サービス
///
/// Open-Meteo API（無料、APIキー不要）を使用して
/// イベントの日時・場所に基づく天気予報を取得する。
/// 結果は3時間のインメモリキャッシュで保持。
class WeatherService {
  WeatherService() : _dio = Dio();

  final Dio _dio;

  /// キャッシュ: key = "lat,lng,date" -> (WeatherHint, timestamp)
  final Map<String, _CacheEntry> _cache = {};

  /// キャッシュの有効期間
  static const Duration _cacheDuration = Duration(hours: 3);

  /// Open-Meteo APIベースURL
  static const String _baseUrl = 'https://api.open-meteo.com/v1/forecast';

  /// イベントの天気を取得
  ///
  /// [latitude] イベント会場の緯度
  /// [longitude] イベント会場の経度
  /// [date] イベントの日時
  ///
  /// 取得失敗時はnullを返す（UIに影響を与えない）。
  Future<WeatherHint?> getWeatherForEvent({
    required double latitude,
    required double longitude,
    required DateTime date,
  }) async {
    final dateStr = DateFormat('yyyy-MM-dd').format(date);
    final cacheKey = '${latitude.toStringAsFixed(2)},${longitude.toStringAsFixed(2)},$dateStr';

    // キャッシュチェック
    final cached = _cache[cacheKey];
    if (cached != null && !cached.isExpired) {
      return cached.hint;
    }

    try {
      final response = await _dio.get(
        _baseUrl,
        queryParameters: {
          'latitude': latitude,
          'longitude': longitude,
          'daily': 'precipitation_probability_max,weathercode',
          'timezone': 'Asia/Tokyo',
          'start_date': dateStr,
          'end_date': dateStr,
        },
      );

      if (response.statusCode == 200) {
        final data = response.data as Map<String, dynamic>;
        final daily = data['daily'] as Map<String, dynamic>;

        final weatherCodes = daily['weathercode'] as List<dynamic>;
        final precipProbs =
            daily['precipitation_probability_max'] as List<dynamic>;

        if (weatherCodes.isEmpty || precipProbs.isEmpty) {
          return null;
        }

        final weatherCode = (weatherCodes[0] as num).toInt();
        final precipProb = (precipProbs[0] as num).toInt();
        final condition = _mapWeatherCode(weatherCode);

        final hint = WeatherHint(
          condition: condition,
          precipitationProbability: precipProb,
          isIndoorRecommended:
              condition == WeatherCondition.rainy ||
              condition == WeatherCondition.snowy ||
              precipProb >= 60,
        );

        // キャッシュに保存
        _cache[cacheKey] = _CacheEntry(hint: hint, createdAt: DateTime.now());

        return hint;
      }
    } catch (_) {
      // API障害時はnull返却。UIは天気情報なしで通常表示。
    }

    return null;
  }

  /// Open-Meteo weather codeからWeatherConditionへのマッピング
  ///
  /// WMO Weather interpretation codes:
  /// 0, 1: 晴れ
  /// 2, 3: 曇り
  /// 45, 48: 霧（曇り扱い）
  /// 51-67: 雨
  /// 71-77: 雪
  /// 80-82: にわか雨
  /// 85, 86: にわか雪
  /// 95-99: 雷雨（雨扱い）
  WeatherCondition _mapWeatherCode(int code) {
    if (code <= 1) {
      return WeatherCondition.sunny;
    } else if (code <= 3 || code == 45 || code == 48) {
      return WeatherCondition.cloudy;
    } else if ((code >= 51 && code <= 67) ||
        (code >= 80 && code <= 82) ||
        (code >= 95 && code <= 99)) {
      return WeatherCondition.rainy;
    } else if ((code >= 71 && code <= 77) || code == 85 || code == 86) {
      return WeatherCondition.snowy;
    }
    // 未知のコードは晴れ扱い（デフォルト）
    return WeatherCondition.sunny;
  }
}

/// キャッシュエントリ
class _CacheEntry {
  final WeatherHint hint;
  final DateTime createdAt;

  _CacheEntry({required this.hint, required this.createdAt});

  bool get isExpired =>
      DateTime.now().difference(createdAt) > WeatherService._cacheDuration;
}
