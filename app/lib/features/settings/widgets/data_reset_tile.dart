import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router.dart';
import '../../../core/api/api_error.dart';
import '../../../core/session/session_providers.dart';

/// データリセット(端末内の全データを削除し、次回起動で新しいゲストを発行)。
class DataResetTile extends ConsumerWidget {
  const DataResetTile({super.key});

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('データをリセットしますか?'),
        content: const Text(
          'この端末のゲスト情報・設定をすべて削除し、新しいゲストとして始め直します。事業者の登録もこの端末から外れます(引き継ぎコードで戻せます)。元に戻せません。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('リセットする'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(authStateProvider.notifier).resetAllData();
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ApiException.messageOf(e))));
      return;
    }
    if (context.mounted) await AppRouter.restartApp(context);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final error = Theme.of(context).colorScheme.error;
    return ListTile(
      leading: Icon(Icons.delete_forever_outlined, color: error),
      title: Text('データをリセット', style: TextStyle(color: error)),
      subtitle: const Text('この端末の全データを削除します'),
      onTap: () => _reset(context, ref),
    );
  }
}
