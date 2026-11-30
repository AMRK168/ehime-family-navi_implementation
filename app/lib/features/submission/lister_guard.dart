import 'package:flutter/material.dart';

import '../../core/api/api_error.dart';
import '../../core/storage/prefs_providers.dart';

/// 掲載者コードが無効になったときの案内文。
const String kListerRevokedMessage = 'コードが無効になりました';

/// 掲載者コードを運営側が拒否した(`FORBIDDEN`)か。
bool isListerForbidden(Object? error) =>
    error is ApiException && error.code == 'FORBIDDEN';

/// 端末のコードを消して(掲載管理タブが自動で消える)、案内を出す。
Future<void> revokeListerCode(
  ListerCodeNotifier notifier,
  ScaffoldMessengerState messenger,
) {
  messenger.showSnackBar(const SnackBar(content: Text(kListerRevokedMessage)));
  return notifier.clear();
}
