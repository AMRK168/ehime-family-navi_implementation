import 'package:flutter/material.dart';

import '../../../app/theme.dart';

/// 検索方法カードのパステルなアイコン枠の配色(design_spec 6.5)。
/// `AppTheme` に該当する定数が無いため、ここ1か所だけで定義する。
@immutable
class SearchTone {
  const SearchTone({required this.background, required this.foreground});

  /// アイコン枠の背景(淡い色)。
  final Color background;

  /// アイコンの色。
  final Color foreground;
}

abstract final class SearchTones {
  /// キーワード = 緑。
  static const keyword = SearchTone(
    background: Color(0xFFE0F5E6),
    foreground: Color(0xFF2E9E5B),
  );

  /// 地図 = 青。
  static const map = SearchTone(
    background: Color(0xFFE0EEFF),
    foreground: Color(0xFF3D7FE0),
  );

  /// おすすめ = 紫。
  static const recommend = SearchTone(
    background: Color(0xFFEFE8FF),
    foreground: AppTheme.purple,
  );

  /// 日付 = オレンジ。
  static const date = SearchTone(
    background: Color(0xFFFFEBD6),
    foreground: Color(0xFFF08A24),
  );
}
