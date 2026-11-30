import 'package:flutter/material.dart';

/// 地図の上に重ねる操作ボタン(「なぞる」ON/OFF と「範囲をクリア」)とガイド文。
class MapDrawControls extends StatelessWidget {
  const MapDrawControls({
    super.key,
    required this.drawing,
    required this.hasArea,
    required this.busy,
    required this.onToggleDrawing,
    required this.onClear,
  });

  final bool drawing;
  final bool hasArea;

  /// なぞった軌跡を座標に変換している間。
  final bool busy;
  final VoidCallback onToggleDrawing;
  final VoidCallback onClear;

  static const _compact = EdgeInsets.symmetric(horizontal: 16, vertical: 10);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(padding: _compact),
                onPressed: busy ? null : onToggleDrawing,
                icon: Icon(drawing ? Icons.close : Icons.gesture),
                label: Text(drawing ? 'なぞるのをやめる' : 'なぞる'),
              ),
              if (hasArea && !drawing)
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(padding: _compact),
                  onPressed: busy ? null : onClear,
                  icon: const Icon(Icons.layers_clear_outlined),
                  label: const Text('範囲をクリア'),
                ),
            ],
          ),
          if (drawing)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Text(
                    '探したい範囲を指で囲んでください',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
