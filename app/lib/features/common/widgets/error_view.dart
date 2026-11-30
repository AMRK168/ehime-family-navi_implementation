import 'package:flutter/material.dart';

import '../../../core/api/api_error.dart';

/// エラー表示と再試行ボタン。ネットワーク断(`NETWORK`)はオフライン表示にする。
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});

  /// 通常は [ApiException]。それ以外は汎用メッセージを出す。
  final Object error;
  final VoidCallback? onRetry;

  bool get _isOffline =>
      error is ApiException && (error as ApiException).isNetwork;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _isOffline ? Icons.wifi_off : Icons.error_outline,
              size: 48,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              ApiException.messageOf(error),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 24),
              FilledButton(onPressed: onRetry, child: const Text('再試行')),
            ],
          ],
        ),
      ),
    );
  }
}
