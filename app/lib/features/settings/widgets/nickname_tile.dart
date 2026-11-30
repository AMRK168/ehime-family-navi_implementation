import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/prefs_providers.dart';
import 'nickname_edit_dialog.dart';

/// ニックネーム(任意・端末内のみ)の表示と編集。
class NicknameTile extends ConsumerWidget {
  const NicknameTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nickname = ref.watch(nicknameProvider);
    return ListTile(
      leading: const Icon(Icons.person_outline),
      title: const Text('ニックネーム'),
      subtitle: Text(
        nickname.isEmpty ? '未設定(任意)' : nickname,
      ),
      trailing: const Icon(Icons.edit_outlined),
      onTap: () async {
        final result = await NicknameEditDialog.show(context, nickname);
        if (result != null) {
          await ref.read(nicknameProvider.notifier).set(result);
        }
      },
    );
  }
}
