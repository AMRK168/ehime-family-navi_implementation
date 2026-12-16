import 'package:flutter/material.dart';

import '../../../models/thread.dart';

/// 申請の状態(確認中 / 掲載中 / 見送り / 取り下げ / 停止中 / 掲載終了)の小さな札。
class ThreadStatusChip extends StatelessWidget {
  const ThreadStatusChip({super.key, required this.status});

  /// [ThreadSubmissionStatus]。
  final String status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (background, foreground) = switch (status) {
      ThreadSubmissionStatus.published => (
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      ThreadSubmissionStatus.received => (
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      ThreadSubmissionStatus.suspended || ThreadSubmissionStatus.rejected => (
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
      _ => (scheme.surfaceContainerHighest, scheme.onSurface),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        ThreadSubmissionStatus.labelOf(status),
        style: theme.textTheme.bodySmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
