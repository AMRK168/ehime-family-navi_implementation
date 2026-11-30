import '../../repositories/auth_repository.dart';
import '../api/api_error.dart';
import '../storage/secure_storage.dart';

/// ゲストセッションの復元・更新(api_contract 1.2 / screen_spec S-00)。
///
/// 手順: 保存済み refreshToken で `/auth/refresh` → サーバーが拒否(4xx)したら `/auth/guest` で再発行。
/// ネットワーク断や 5xx では再発行せず例外を返す(利用者の同一性を失わないため)。
/// 起動時の復元と 401 時の更新が同時に走っても、実行は常に1本にまとめる。
class SessionService {
  SessionService({
    required this._auth,
    required this._store,
    required this._onUserIdChanged,
  });

  final AuthRepository _auth;
  final SecureStore _store;

  /// ゲストを再発行して userId が確定/変化したときに呼ぶ。
  final void Function(String userId) _onUserIdChanged;

  Future<({String userId, String accessToken})>? _inflight;

  /// 起動時: セッションを復元(なければ発行)し userId を返す。失敗時は [ApiException]。
  Future<String> restoreOrIssue() async => (await _shared()).userId;

  /// 401 時: 新しいアクセストークンを返す。得られなければ null。
  Future<String?> renewAccessToken() async {
    try {
      return (await _shared()).accessToken;
    } on ApiException {
      return null;
    }
  }

  Future<({String userId, String accessToken})> _shared() {
    final running = _inflight;
    if (running != null) return running;
    final future = _run().whenComplete(() => _inflight = null);
    _inflight = future;
    return future;
  }

  Future<({String userId, String accessToken})> _run() async {
    final refreshToken = await _store.readRefreshToken();
    final userId = await _store.readUserId();
    if (refreshToken != null && userId != null) {
      try {
        final grant = await _auth.refresh(refreshToken);
        await _store.saveAccessToken(grant.accessToken);
        return (userId: userId, accessToken: grant.accessToken);
      } on ApiException catch (e) {
        if (!e.isClientRejection) rethrow;
      }
    }
    final tokens = await _auth.issueGuest();
    await _store.saveSession(tokens);
    _onUserIdChanged(tokens.userId);
    return (userId: tokens.userId, accessToken: tokens.accessToken);
  }

  /// データリセット用。保存済みトークンを消す。
  Future<void> clear() => _store.clear();
}
