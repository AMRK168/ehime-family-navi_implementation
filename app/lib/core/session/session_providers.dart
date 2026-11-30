import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/auth_repository.dart';
import '../api/plain_dio.dart';
import '../storage/prefs_providers.dart';
import '../storage/secure_storage.dart';
import 'session_service.dart';

/// 認証状態。[userId] が null の間は未確立(起動中・失敗)。
class AuthState {
  const AuthState({this.userId});

  final String? userId;

  bool get isAuthenticated => userId != null;
}

/// ゲストセッションの復元・再発行を担当する。
/// AuthRepository は認証インターセプタを通さない Dio(`plainDioProvider`)で使う。
final sessionServiceProvider = Provider<SessionService>(
  (ref) => SessionService(
    auth: AuthRepository(ref.watch(plainDioProvider)),
    store: ref.watch(secureStoreProvider),
    onUserIdChanged: (userId) =>
        ref.read(authStateProvider.notifier).userIdChanged(userId),
  ),
);

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState();

  /// S-00 から呼ぶ。保存トークンで復元、なければ/拒否されたらゲスト発行。失敗時は例外。
  Future<void> start() async {
    final userId = await ref.read(sessionServiceProvider).restoreOrIssue();
    state = AuthState(userId: userId);
  }

  /// 401 更新中にゲストが再発行されたとき SessionService から呼ばれる。
  void userIdChanged(String userId) => state = AuthState(userId: userId);

  /// データリセット: トークンと端末内の全設定・ログキューを消す。
  /// 呼んだ後は `AppRouter.restartApp(context)` で S-00 へ戻すこと。
  Future<void> resetAllData() async {
    await ref.read(sessionServiceProvider).clear();
    await ref.read(localPrefsProvider).clearAll();
    ref.invalidate(listerCodeProvider);
    ref.invalidate(themeModeProvider);
    ref.invalidate(nicknameProvider);
    state = const AuthState();
  }
}

final authStateProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// 現在のゲストユーザーID。**ユーザーIDの唯一の取得元**(他で定義しない)。
/// S-00 完了前は null。MainNavigation 以降の画面では常に non-null。
final currentUserIdProvider = Provider<String?>(
  (ref) => ref.watch(authStateProvider.select((s) => s.userId)),
);
