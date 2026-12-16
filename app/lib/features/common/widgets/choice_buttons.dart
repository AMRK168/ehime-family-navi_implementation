import 'package:flutter/material.dart';

/// はっきり見える選択ボタン(申請フォームの「開催日の決め方」「時間」「参加費」など)。
///
/// 標準の Chip / SegmentedButton は、文字が小さく、選択中の色が背景の色に近くて
/// 選んだものが分かりにくかった(2026-12-15 の指摘)。そこで次のようにする。
///  - 高さ 44 以上・文字 15px(押しやすく読みやすい)
///  - 選択中: 濃い紫の地に白い文字とチェック。選んでいない: 白い地に濃い文字と灰色の枠
///  - 影や色の重ね(Material の tint)は付けない
class ChoiceButton extends StatelessWidget {
  const ChoiceButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
    this.compact = false,
  });

  final String label;
  final bool selected;

  /// null なら押せない(送信中など)。
  final VoidCallback? onPressed;

  /// 曜日・第n など短い文字の小さめのボタン(それでも高さ 40)。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    final background = selected ? scheme.primary : scheme.surface;
    final foreground = selected ? scheme.onPrimary : scheme.onSurface;
    // テーマの outline は薄く、選んでいないボタンの境目が見えにくかったので、文字色を薄めた濃さにする。
    final border = selected
        ? scheme.primary
        : scheme.onSurface.withValues(alpha: 0.35);
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Material(
          color: background,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: border, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: compact ? 40 : 44,
                minWidth: compact ? 44 : 64,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 12 : 16,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (selected) ...[
                      Icon(Icons.check, size: 18, color: foreground),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: compact ? 14 : 15,
                        fontWeight: FontWeight.w700,
                        color: foreground,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [ChoiceButton] を折り返して並べる。
class ChoiceButtons<T> extends StatelessWidget {
  const ChoiceButtons({
    super.key,
    required this.options,
    required this.isSelected,
    required this.onPressed,
    this.compact = false,
  });

  /// 値と表示名。
  final List<(T, String)> options;
  final bool Function(T value) isSelected;

  /// null なら押せない。
  final ValueChanged<T>? onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final onPressed = this.onPressed;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (value, label) in options)
          ChoiceButton(
            label: label,
            selected: isSelected(value),
            compact: compact,
            onPressed: onPressed == null ? null : () => onPressed(value),
          ),
      ],
    );
  }
}
