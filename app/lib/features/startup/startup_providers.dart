import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/session_providers.dart';

/// S-00: ゲストセッションの復元/発行。失敗時は error になり、`ref.invalidate` で再試行できる。
final startupProvider = FutureProvider.autoDispose<void>((ref) async {
  await ref.read(authStateProvider.notifier).start();
});
