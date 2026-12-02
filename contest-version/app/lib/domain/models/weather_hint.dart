import 'package:flutter/material.dart';

/// 天候条件の列挙型
enum WeatherCondition { sunny, cloudy, rainy, snowy }

/// イベントの天気ヒント
///
/// イベントの日時・場所に基づいた天候情報を保持し、
/// UIに「にじみ出る」形で表示するためのモデル。
/// ポップアップやバナーは使わず、カードの左端ボーダー色と
/// 右上の小さいテキストで天候を伝える。
class WeatherHint {
  final WeatherCondition condition;
  final int precipitationProbability; // 0-100
  final bool isIndoorRecommended;

  const WeatherHint({
    required this.condition,
    required this.precipitationProbability,
    required this.isIndoorRecommended,
  });

  /// カード左端に表示する天候インジケーターの色
  Color get indicatorColor {
    switch (condition) {
      case WeatherCondition.sunny:
        return const Color(0xFFFF8C00); // orange - 晴れ（デフォルト、溶け込む）
      case WeatherCondition.cloudy:
        return const Color(0xFF9E9E9E); // gray
      case WeatherCondition.rainy:
        return const Color(0xFF2196F3); // blue
      case WeatherCondition.snowy:
        return const Color(0xFFB3E5FC); // light blue
    }
  }

  /// カード右上に表示する短いラベル（降水確率40%以上の場合のみ）
  String? get shortLabel {
    if (precipitationProbability >= 40) {
      return '☂ $precipitationProbability%';
    }
    return null;
  }
}
