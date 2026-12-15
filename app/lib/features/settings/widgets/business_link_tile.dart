import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/session/business_providers.dart';
import '../business_link_sheet.dart';

/// 「事業者の引き継ぎ」。引き継ぎコードの入力シートを開く。事業者なら、そのことを添える。
class BusinessLinkTile extends ConsumerWidget {
  const BusinessLinkTile({super.key});

  static const String linkedText = 'この端末は事業者として登録されています';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isBusiness = ref.watch(isBusinessProvider).valueOrNull ?? false;
    return ListTile(
      leading: Icon(isBusiness ? Icons.storefront : Icons.storefront_outlined),
      title: const Text('事業者の引き継ぎ'),
      subtitle: Text(
        isBusiness ? linkedText : '運営から届いた引き継ぎコードで、この端末でも掲載管理が使えます',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => BusinessLinkSheet.show(context),
    );
  }
}
