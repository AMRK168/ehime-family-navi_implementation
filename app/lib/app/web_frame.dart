import 'package:flutter/material.dart';

import 'theme.dart';

/// ブラウザの横幅が広いとき、アプリを中央の縦長カラムに収める。
///
/// スマホ向けのレイアウトをそのまま PC のブラウザで引き伸ばさないための枠。
/// 幅が [maxWidth] 以下なら何もしない。
class WebFrame extends StatelessWidget {
  const WebFrame({super.key, required this.child});

  final Widget child;

  /// アプリ本体の最大幅(論理ピクセル)。
  static const double maxWidth = 600;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width <= maxWidth) return child;

    final isLight = Theme.of(context).brightness == Brightness.light;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: isLight ? AppTheme.bgGradient : null,
        color: isLight ? null : Theme.of(context).colorScheme.surface,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          // 枠の内側を別の MediaQuery にして、画面幅依存のレイアウトを枠の幅で計算させる。
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: Size(maxWidth, MediaQuery.sizeOf(context).height),
            ),
            child: ClipRect(child: child),
          ),
        ),
      ),
    );
  }
}
