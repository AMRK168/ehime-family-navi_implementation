import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/prefs_providers.dart';
import '../../submission/code_register_sheet.dart';

/// 掲載者コードの登録(シート)と削除(確認ダイアログ → clear)。
class ListerCodeTile extends ConsumerWidget {
  const ListerCodeTile({super.key});

  /// コード全体は画面に出さず、末尾4文字だけ見せる。
  static String _masked(String code) =>
      code.length > 4 ? '••••${code.substring(code.length - 4)}' : '登録済み';

  Future<void> _confirmRemove(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('掲載者コードを削除しますか?'),
        content: const Text('削除すると「掲載管理」が使えなくなります。再び使うにはコードの再登録が必要です。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('削除する'),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(listerCodeProvider.notifier).clear();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final code = ref.watch(listerCodeProvider);
    if (code == null) {
      return ListTile(
        leading: const Icon(Icons.vpn_key_outlined),
        title: const Text('掲載者コードを登録'),
        subtitle: const Text('運営から届いたコードで掲載管理が使えます'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => CodeRegisterSheet.show(context),
      );
    }
    return ListTile(
      leading: const Icon(Icons.vpn_key),
      title: const Text('掲載者コード'),
      subtitle: Text(_masked(code)),
      trailing: IconButton(
        icon: const Icon(Icons.delete_outline),
        tooltip: '削除',
        onPressed: () => _confirmRemove(context, ref),
      ),
    );
  }
}
