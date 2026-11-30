import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'error_view.dart';

/// `AsyncValue` の loading / error(再試行) / empty / data を共通表示する。
///
/// ```dart
/// AsyncValueView<List<Event>>(
///   value: ref.watch(xxxProvider),
///   onRetry: () => ref.invalidate(xxxProvider),
///   emptyMessage: 'イベントが見つかりませんでした',
///   data: (events) => ListView(...),
/// )
/// ```
class AsyncValueView<T> extends StatelessWidget {
  const AsyncValueView({
    super.key,
    required this.value,
    required this.data,
    this.onRetry,
    this.isEmpty,
    this.emptyMessage = '該当するものがありません',
    this.emptyIcon = Icons.inbox_outlined,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;

  /// エラー時の「再試行」。null なら再試行ボタンを出さない。
  final VoidCallback? onRetry;

  /// 空判定。省略時は `Iterable` が空のとき空扱い。
  final bool Function(T data)? isEmpty;
  final String emptyMessage;
  final IconData emptyIcon;

  bool _isEmpty(T v) => isEmpty?.call(v) ?? (v is Iterable && v.isEmpty);

  @override
  Widget build(BuildContext context) {
    return value.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => ErrorView(error: error, onRetry: onRetry),
      data: (v) => _isEmpty(v)
          ? _EmptyView(message: emptyMessage, icon: emptyIcon)
          : data(v),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({required this.message, required this.icon});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: theme.colorScheme.outline),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
