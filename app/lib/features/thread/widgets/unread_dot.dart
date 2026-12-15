import 'package:flutter/material.dart';

/// 未読の印(小さな赤い点)。
class UnreadDot extends StatelessWidget {
  const UnreadDot({super.key, this.size = 8});

  final double size;

  /// 読み上げ・テスト用のラベル。
  static const String semanticLabel = '未読';

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.error,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
