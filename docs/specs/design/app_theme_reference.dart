// ============================================================================
// 【参照用】前回アプリ（Completed_0708_ehime）のデザイン定義をそのままコピー
// ----------------------------------------------------------------------------
// 出典: Completed_0708_ehime/lib/config/app_theme.dart
// 目的: v2 のデザインを前回アプリに寄せるための「原本」。実装時にこのテーマを
//       基準にする（色・角丸・ボタン形状・ナビ・遷移アニメ等）。
// 注意: これは参照用のコピー。v2実装では lib/app/theme.dart 等として配置し直す。
//       みかんオレンジ(#FF8C00)は旧仕様書の誤記で、実機は下記のラベンダー×コーラル。
// ============================================================================

import 'package:flutter/material.dart';

/// えひめファミリーナビ テーマ
/// デザイン方向性: ラベンダー×コーラル グラデーション + ラウンド + クリーンUI
/// 参考: 提供されたスクリーンショット
class AppTheme {
  // カラーパレット
  static const purple = Color(0xFF7B61FF);
  static const lavender = Color(0xFFB48CFF);
  static const coral = Color(0xFFFF7B6B);
  static const pink = Color(0xFFFF9BAB);
  static const darkNavy = Color(0xFF1A1A2E);
  static const mediumText = Color(0xFF4A4A6A);
  static const lightText = Color(0xFF9898B0);
  static const bgLight = Color(0xFFF8F6FF);
  static const cardWhite = Colors.white;
  static const borderLight = Color(0xFFF0ECF8);
  static const inputBg = Color(0xFFF5F3FA);

  /// メインのグラデーション（パープル→コーラル）
  static const mainGradient = LinearGradient(
    colors: [purple, coral],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// 背景のグラデーション（淡いラベンダー）
  static const bgGradient = LinearGradient(
    colors: [Color(0xFFF0ECFF), Color(0xFFFFF0F0), Color(0xFFF8F6FF)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static ThemeData build({required Brightness brightness}) {
    final isLight = brightness == Brightness.light;

    return ThemeData(
      brightness: brightness,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: isLight ? purple : lavender,
        onPrimary: Colors.white,
        secondary: isLight ? coral : pink,
        onSecondary: Colors.white,
        error: const Color(0xFFE53935),
        onError: Colors.white,
        surface: isLight ? bgLight : const Color(0xFF1A1A2E),
        onSurface: isLight ? darkNavy : const Color(0xFFF0ECF8),
        primaryContainer: isLight
            ? const Color(0xFFF0ECFF)
            : const Color(0xFF2A2050),
        onPrimaryContainer: isLight ? purple : lavender,
        secondaryContainer: isLight
            ? const Color(0xFFFFF0EE)
            : const Color(0xFF4A2020),
        onSecondaryContainer: isLight ? coral : pink,
        surfaceContainerHighest: isLight
            ? const Color(0xFFF0ECF8)
            : const Color(0xFF2A2A3E),
        outline: isLight ? borderLight : const Color(0xFF4A4A5E),
      ),
      useMaterial3: true,

      // タイポグラフィ
      textTheme: TextTheme(
        headlineLarge: TextStyle(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          color: isLight ? darkNavy : null,
        ),
        headlineSmall: TextStyle(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: isLight ? darkNavy : null,
        ),
        titleLarge: TextStyle(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: isLight ? darkNavy : null,
        ),
        titleMedium: TextStyle(
          fontWeight: FontWeight.w600,
          color: isLight ? mediumText : null,
        ),
        bodyLarge: TextStyle(
          fontSize: 16,
          height: 1.5,
          color: isLight ? mediumText : null,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          height: 1.5,
          color: isLight ? mediumText : null,
        ),
        bodySmall: TextStyle(
          fontSize: 12,
          height: 1.4,
          color: isLight ? lightText : null,
        ),
        labelLarge: const TextStyle(
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),

      // 背景
      scaffoldBackgroundColor: isLight ? bgLight : null,

      // AppBar
      appBarTheme: AppBarTheme(
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: isLight ? darkNavy : null,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: isLight ? darkNavy : Colors.white,
        ),
      ),

      // カード
      cardTheme: CardThemeData(
        elevation: 0,
        color: isLight ? cardWhite : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: isLight
              ? const BorderSide(color: borderLight, width: 1)
              : BorderSide.none,
        ),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      ),

      // FilledButton
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: purple,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(50),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),

      // OutlinedButton: ピンク系アウトライン
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: purple,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(50),
          ),
          side: BorderSide(color: pink.withValues(alpha: 0.5), width: 1.5),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),

      // ElevatedButton
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: purple,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(50),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),

      // Chip
      chipTheme: ChipThemeData(
        backgroundColor: isLight ? const Color(0xFFF5F0FF) : null,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: isLight ? purple : null,
        ),
      ),

      // InputDecoration
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: purple, width: 1.5),
        ),
        filled: true,
        fillColor: isLight ? inputBg : null,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 16,
        ),
        hintStyle: TextStyle(color: isLight ? lightText : null),
      ),

      // NavigationBar
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        height: 90,
        backgroundColor: isLight ? Colors.white : null,
        surfaceTintColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        indicatorColor: isLight ? const Color(0xFFF0ECFF) : null,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: purple, size: 26);
          }
          return IconThemeData(color: isLight ? lightText : null, size: 24);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: purple,
            );
          }
          return TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: isLight ? lightText : null,
          );
        }),
      ),

      // Dialog
      dialogTheme: DialogThemeData(
        backgroundColor: isLight ? Colors.white : null,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: isLight ? darkNavy : null,
        ),
      ),

      // SnackBar
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: darkNavy,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
      ),

      // ListTile
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      ),

      // Divider
      dividerTheme: DividerThemeData(
        space: 1,
        thickness: 0.5,
        color: isLight ? borderLight : null,
      ),

      // FAB: グラデーション風
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 4,
        backgroundColor: coral,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),

      // ページ遷移
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          TargetPlatform.android: const _SoftPageTransitionBuilder(),
          TargetPlatform.iOS: const _SoftPageTransitionBuilder(),
          TargetPlatform.windows: const _SoftPageTransitionBuilder(),
        },
      ),
    );
  }
}

/// やさしいフェード＋スライドアップのページ遷移
class _SoftPageTransitionBuilder extends PageTransitionsBuilder {
  const _SoftPageTransitionBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero)
            .animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            ),
        child: child,
      ),
    );
  }
}
