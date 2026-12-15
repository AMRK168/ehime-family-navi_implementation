import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/repository_providers.dart';
import 'session_providers.dart';

/// この端末(ゲスト)が事業者のメンバーか(`GET /me/business`)。true なら「掲載管理」タブが出る。
///
/// 権限はサーバーがゲスト ID で決める(コードは持たない)。ゲストが変わると取り直す。
/// 取得に失敗したときは false(タブを出さない)。権限が変わったら `ref.invalidate(isBusinessProvider)`。
final isBusinessProvider = FutureProvider<bool>((ref) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return false;
  final repository = ref.watch(businessRepositoryProvider);
  try {
    return await repository.me();
  } on Object {
    return false;
  }
});
